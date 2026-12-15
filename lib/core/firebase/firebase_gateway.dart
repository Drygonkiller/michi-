import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import '../study_repository.dart';
import '../../features/content/content_validator.dart';
import 'account_operation_queue.dart';
import 'account_preferences.dart';
import 'account_profile.dart';
import 'account_profile_queue.dart';
import 'firebase_configuration.dart';
import 'package_download.dart';
import 'package_media_cache.dart';
import 'online_library.dart';

export 'online_library.dart' show OnlineLibraryReceipt;

/// Safe interface text; SDK exceptions may contain credential details.
class GoogleAccountSignInFailure implements Exception {
  const GoogleAccountSignInFailure(
    this.message, {
    this.accountConnected = false,
  });
  final String message;
  final bool accountConnected;
  @override
  String toString() => message;
}

/// The local repository is always usable. No Firebase instance is accessed until
/// native registration files or complete real Dart configuration initialize.
class FirebaseGateway {
  FirebaseGateway(this.repo, {this.remoteQuestionContentEnabled = true});
  final StudyRepository repo;
  final bool remoteQuestionContentEnabled;
  bool _configured = false;
  String? _initializationError;
  Future<void>? _syncing;
  Future<OnlineLibraryReceipt>? _loadingOnlineLibrary;
  final _accountOperations = AccountOperationQueue();
  final _profileQueue = AccountProfileQueue();
  StreamSubscription<String>? _tokenSubscription;
  static bool _crashHandlersInstalled = false;
  static Future<void>? _googleSignInInitialization;
  static const _networkTimeout = Duration(seconds: 15);
  bool get configured => _configured;
  bool get googleSignInSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  bool get trustedFunctionsEnabled => const bool.fromEnvironment(
    'MICHI_ENABLE_CLOUD_FUNCTIONS',
    defaultValue: false,
  );
  String? get initializationError => _initializationError;
  User? get user => _configured ? FirebaseAuth.instance.currentUser : null;
  Stream<User?> get authChanges => _configured
      ? FirebaseAuth.instance.authStateChanges()
      : Stream<User?>.value(null);
  FirebaseFirestore get firestore {
    _requireConfigured();
    return FirebaseFirestore.instance;
  }

  FirebaseFunctions get functions {
    _requireConfigured();
    if (!trustedFunctionsEnabled) {
      throw StateError('This feature is not available yet.');
    }
    return FirebaseFunctions.instanceFor(region: 'asia-northeast1');
  }

  Future<void> initialize() async {
    if (_configured) return;
    const config = FirebaseClientConfiguration.environment;
    final source = config.source(
      isWeb: kIsWeb,
      platform: defaultTargetPlatform,
    );
    _initializationError = config.configurationError(
      isWeb: kIsWeb,
      platform: defaultTargetPlatform,
    );
    if (_initializationError != null) return;
    var initializingCore = true;
    try {
      if (!Firebase.apps.any((app) => app.name == '[DEFAULT]')) {
        if (source == FirebaseConfigurationSource.nativeResources) {
          // Let Android/Apple SDKs read google-services/GoogleService-Info.
          // Missing native resources fail here and preserve guest study.
          await Firebase.initializeApp();
        } else {
          await Firebase.initializeApp(
            options: FirebaseOptions(
              apiKey: config.apiKey,
              appId: config.appId,
              projectId: config.projectId,
              messagingSenderId: config.messagingSenderId,
              storageBucket: config.storageBucket.isEmpty
                  ? null
                  : config.storageBucket,
              authDomain: config.authDomain.isEmpty ? null : config.authDomain,
              iosBundleId: config.iosBundleId.isEmpty
                  ? null
                  : config.iosBundleId,
            ),
          );
        }
      }
      initializingCore = false;
      final debugAppCheck = FirebaseClientConfiguration.useNativeDebugAppCheck(
        requested: const bool.fromEnvironment('FIREBASE_APP_CHECK_DEBUG'),
        debugBuild: kDebugMode,
        isWeb: kIsWeb,
      );
      await FirebaseAppCheck.instance.activate(
        providerWeb: kIsWeb
            ? ReCaptchaV3Provider(config.recaptchaSiteKey)
            : null,
        providerAndroid: debugAppCheck
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: debugAppCheck
            ? const AppleDebugProvider()
            : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
      _configured = true;
      _initializationError = null;
    } catch (_) {
      _configured = false;
      _initializationError =
          initializingCore &&
              source == FirebaseConfigurationSource.nativeResources
          ? 'Native Firebase setup is unavailable. Add your Android google-services.json or iOS GoogleService-Info.plist and rebuild. Guest study remains available.'
          : 'Cloud initialization failed. Check your Firebase registration and App Check setup. Guest study remains available.';
      return;
    }
    // Optional diagnostics/remote metadata must not disable working Auth and
    // Firestore when a device is offline or a reporting service is unavailable.
    try {
      final prefs = await SharedPreferences.getInstance();
      final diagnostics = prefs.getBool('analytics') ?? false;
      await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(
        diagnostics,
      );
      if (!kIsWeb) {
        await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
          diagnostics,
        );
        if (!_crashHandlersInstalled) {
          _crashHandlersInstalled = true;
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            previous?.call(details);
            unawaited(
              recordFailure(
                'flutter',
                details.exception,
                details.stack ?? StackTrace.empty,
                fatal: true,
              ),
            );
          };
          final previousAsync = PlatformDispatcher.instance.onError;
          PlatformDispatcher.instance.onError = (error, stack) {
            unawaited(recordFailure('async', error, stack, fatal: true));
            return previousAsync?.call(error, stack) ?? false;
          };
        }
      }
    } catch (_) {
      /* Collection stays disabled unless its SDK accepted explicit consent. */
    }
    try {
      await FirebaseRemoteConfig.instance.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 8),
          minimumFetchInterval: const Duration(hours: 12),
        ),
      );
      await FirebaseRemoteConfig.instance.setDefaults({
        'exam_timing_json': '{}',
      });
      unawaited(
        FirebaseRemoteConfig.instance.fetchAndActivate().catchError(
          (_) => false,
        ),
      );
    } catch (_) {
      /* Published Firestore exam configs and local content remain usable. */
    }
    if (user != null) {
      await _accountOperations.run(_bindLocalAccount);
    }
  }

  void _requireConfigured() {
    if (!_configured) {
      throw StateError(
        'Connect your Firebase project to enable this cloud feature.',
      );
    }
  }

  void _requireRemoteQuestionContent() {
    if (!remoteQuestionContentEnabled) {
      throw StateError('Practice content is supplied by the app.');
    }
    _requireConfigured();
  }

  /// A real published Firestore response is the app's online permission check.
  /// Source.server deliberately rejects cache-only responses on airplane mode.
  Future<void> checkServerConnection() async {
    _requireRemoteQuestionContent();
    final snapshot = await firestore
        .doc('online_library/current')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 6));
    final data = snapshot.data();
    if (data == null) {
      throw StateError('The online study library is unavailable.');
    }
    OnlineLibraryManifest.fromJson(data);
  }

  Future<OnlineLibraryReceipt> loadOnlineLibrary() => _loadingOnlineLibrary ??=
      _loadOnlineLibrary().whenComplete(() => _loadingOnlineLibrary = null);

  Future<OnlineLibraryReceipt> _loadOnlineLibrary() async {
    _requireRemoteQuestionContent();
    final snapshot = await firestore
        .doc('online_library/current')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 6));
    final data = snapshot.data();
    if (data == null) {
      throw StateError('The online study library is unavailable.');
    }
    final manifest = OnlineLibraryManifest.fromJson(data);
    final pages = <String, Map<String, dynamic>>{};
    // Bound simultaneous reads rather than starting an unbounded collection scan.
    for (var start = 0; start < manifest.pageIds.length; start += 4) {
      final ids = manifest.pageIds.skip(start).take(4).toList();
      final results = await Future.wait(
        ids.map(
          (id) => firestore
              .doc('online_library_pages/$id')
              .get(const GetOptions(source: Source.server))
              .timeout(const Duration(seconds: 6)),
        ),
      );
      for (var i = 0; i < results.length; i++) {
        final page = results[i].data();
        if (page == null) {
          throw StateError('The online study library is incomplete.');
        }
        pages[ids[i]] = page;
      }
    }
    final library = validateOnlineLibrary(manifest, pages);
    return repo.importOnlineLibrary(library);
  }

  String _uid() {
    _requireConfigured();
    final uid = user?.uid;
    if (uid == null) throw StateError('Sign in to use this cloud feature.');
    return uid;
  }

  Future<void> _bindLocalAccount() async {
    final uid = _uid();
    final prefs = await SharedPreferences.getInstance();
    final previous = prefs.getString('local_account_uid');
    if (previous != null && previous != uid) {
      await _clearLocalAccount();
    }
    _ensureAccount(uid);
    await prefs.setString('local_account_uid', uid);
  }

  Future<void> signIn(String email, String password) async {
    _requireConfigured();
    await _accountOperations.run(() async {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      await _bindLocalAccount();
    });
    await sync();
  }

  /// Starts only from a learner's explicit button press. Native account
  /// selection belongs to Google's SDK; web uses Firebase's provider popup.
  /// No lightweight authentication or infrastructure credentials are used.
  Future<bool> signInWithGoogle() async {
    _requireConfigured();
    if (!googleSignInSupported) {
      throw const GoogleAccountSignInFailure(
        'Use email sign-in on this device.',
      );
    }
    String? boundUid;
    try {
      final connected = await _accountOperations.run(() async {
        UserCredential credential;
        if (kIsWeb) {
          final provider = GoogleAuthProvider()
            ..setCustomParameters({'prompt': 'select_account'});
          credential = await FirebaseAuth.instance.signInWithPopup(provider);
        } else {
          const serverClientId = String.fromEnvironment(
            'GOOGLE_SIGN_IN_SERVER_CLIENT_ID',
          );
          // Android reads the web OAuth client from google-services.json.
          // Apple reads GIDClientID from Info.plist when Firebase has no ID.
          final iosClientId =
              defaultTargetPlatform == TargetPlatform.iOS ||
                  defaultTargetPlatform == TargetPlatform.macOS
              ? Firebase.app().options.iosClientId
              : null;
          final google = GoogleSignIn.instance;
          await (_googleSignInInitialization ??= google.initialize(
            clientId: iosClientId,
            serverClientId: serverClientId.isEmpty ? null : serverClientId,
          ));
          if (!google.supportsAuthenticate()) {
            throw const GoogleAccountSignInFailure(
              'Use email sign-in on this device.',
            );
          }
          // Clear the SDK's previous selection before showing the chooser.
          // This does not revoke consent or alter the phone's Google accounts.
          await google.signOut();
          final selected = await google.authenticate();
          final token = selected.authentication.idToken;
          if (token == null || token.isEmpty) {
            throw const GoogleAccountSignInFailure(
              'Google could not confirm your account. Please try again.',
            );
          }
          credential = await FirebaseAuth.instance.signInWithCredential(
            GoogleAuthProvider.credential(idToken: token),
          );
        }
        // Bind before network profile work so accounts never share local data.
        try {
          await _bindLocalAccount();
        } catch (_) {
          // A failed local account boundary must not expose another learner's
          // records under the newly authenticated Google identity.
          await FirebaseAuth.instance.signOut();
          rethrow;
        }
        final uid = credential.user!.uid;
        boundUid = uid;
        final prefs = await SharedPreferences.getInstance();
        final initialProfile = initialGoogleProfileFields(
          displayName: credential.user!.displayName,
          devicePreferences: {
            for (final key in profileKeys)
              if (prefs.containsKey(key)) key: prefs.get(key),
          },
        );
        await firestore
            .runTransaction((transaction) async {
              _ensureAccount(uid);
              final profile = firestore.doc('users/$uid');
              final existing = await transaction.get(profile);
              _ensureAccount(uid);
              if (!existing.exists) {
                transaction.set(profile, {
                  ...initialProfile,
                  'createdAt': FieldValue.serverTimestamp(),
                  'updatedAt': FieldValue.serverTimestamp(),
                });
              }
            })
            .timeout(_networkTimeout);
        return true;
      });
      if (connected) await sync();
      return connected;
    } on GoogleSignInException catch (exception) {
      if (exception.code == GoogleSignInExceptionCode.canceled) return false;
      if (exception.code ==
              GoogleSignInExceptionCode.clientConfigurationError ||
          exception.code ==
              GoogleSignInExceptionCode.providerConfigurationError) {
        throw const GoogleAccountSignInFailure(
          'Google sign-in is not ready on this build. Please use email sign-in for now.',
        );
      }
      throw const GoogleAccountSignInFailure(
        'Google could not confirm your account. Please try again.',
      );
    } on FirebaseAuthException catch (exception) {
      if (exception.code == 'popup-closed-by-user' ||
          exception.code == 'cancelled-popup-request') {
        return false;
      }
      final message = switch (exception.code) {
        'network-request-failed' =>
          'Check your internet connection and try again.',
        'account-exists-with-different-credential' =>
          'Sign in with the method you previously used for this email address.',
        'user-disabled' => 'This account is disabled. Contact app support.',
        'operation-not-allowed' => 'Google sign-in is not ready on this build. Please use email sign-in for now.',
        'popup-blocked' =>
          'Allow the Google sign-in popup in your browser and try again.',
        _ => 'Google could not confirm your account. Please try again.',
      };
      throw GoogleAccountSignInFailure(message);
    } on GoogleAccountSignInFailure {
      rethrow;
    } catch (_) {
      if (boundUid != null && user?.uid == boundUid) {
        throw const GoogleAccountSignInFailure(
          'Your account is connected. Study sync will retry when you are online.',
          accountConnected: true,
        );
      }
      throw const GoogleAccountSignInFailure(
        'Google could not confirm your account. Please try again.',
      );
    }
  }

  Future<void> register(String name, String email, String password) async {
    _requireConfigured();
    if (name.trim().isEmpty || name.length > 80) {
      throw StateError('Enter a name with 1–80 characters.');
    }
    await _accountOperations.run(() async {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password,
          );
      // Bind immediately; failed profile/email delivery cannot leave another
      // person's local study attached to this newly authenticated account.
      await _bindLocalAccount();
      await credential.user!.updateDisplayName(name.trim());
      await firestore
          .doc('users/${credential.user!.uid}')
          .set({
            'displayName': name.trim(),
            'settings': <String, dynamic>{},
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_networkTimeout);
      await credential.user!.sendEmailVerification();
    });
    await sync();
  }

  Future<void> resetPassword(String email) async {
    _requireConfigured();
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() async {
    _requireConfigured();
    await _accountOperations.run(() async {
      // A device-registration network failure must not keep an account open.
      await _removeDevice().catchError((_) {});
      await FirebaseAuth.instance.signOut();
      await _signOutGoogle();
      await _clearLocalAccount();
    });
  }

  Future<void> _signOutGoogle() async {
    if (kIsWeb || _googleSignInInitialization == null) return;
    try {
      await _googleSignInInitialization;
      await GoogleSignIn.instance.signOut().timeout(_networkTimeout);
    } catch (_) {
      // Firebase logout and local privacy cleanup must always finish.
    }
  }

  Future<void> deleteAccount(String password) async {
    await _accountOperations.run(() => _deleteAccount(password));
  }

  Future<void> _deleteAccount(String password) async {
    final callableFunctions = functions;
    final current = user;
    if (current == null || current.email == null) {
      throw StateError('Sign in to delete your account.');
    }
    await current.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: current.email!, password: password),
    );
    await current.getIdToken(true);
    await callableFunctions.httpsCallable('deleteMyAccount').call<void>();
    await _removeDevice().catchError((_) {});
    await FirebaseAuth.instance.signOut();
    await _signOutGoogle();
    await _clearLocalAccount();
  }

  /// Downloads are shared educational content; personal records/preferences
  /// are cleared after logout, deletion, or switching authenticated accounts.
  Future<void> _clearLocalAccount() async {
    await repo.clearUserData();
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key == 'local_account_uid' ||
          key.startsWith('cloud_cursor_') ||
          key.startsWith('pending_profile_') ||
          key.startsWith('synced_packages_') ||
          profileKeys.contains(key) ||
          [
            'onboarded',
            'notification_device_id',
            'notificationContent',
            'notificationExam',
            'notificationStudy',
            'notifyContent',
            'notifyExam',
            'notifyStudy',
            'reminder',
          ].contains(key)) {
        await prefs.remove(key);
      }
    }
    await setDiagnosticsEnabled(false).catchError((_) {});
  }

  void _ensureAccount(String uid) {
    if (user?.uid != uid) {
      throw StateError('Account changed. Retry after signing in.');
    }
  }

  Future<bool> isAdmin() async {
    if (user == null) return false;
    final token = await user!.getIdTokenResult(true);
    if (token.claims?['admin'] != true) return false;
    final admin = await firestore
        .doc('admins/${user!.uid}')
        .get(const GetOptions(source: Source.server));
    return admin.data()?['enabled'] == true;
  }

  Future<void> sync() => _syncing ??= _accountOperations
      .run(_sync)
      .catchError((Object error, StackTrace stack) {
        unawaited(recordFailure('sync', error, stack));
        throw error;
      })
      .whenComplete(() => _syncing = null);
  Future<void> _sync() async {
    final uid = _uid();
    await _bindLocalAccount();
    await _flushProfile(uid);
    await _syncPackages(uid);
    while (true) {
      final pending = await repo.pendingSync();
      if (pending.isEmpty) break;
      for (final row in pending) {
        if (user?.uid != uid) {
          throw StateError(
            'Account changed during sync. Retry after signing in.',
          );
        }
        final kind = row['kind'].toString();
        if (![
          'progress',
          'bookmarks',
          'notes',
          'exam_history',
          'packages',
        ].contains(kind)) {
          throw StateError('Unsupported study record in the sync queue.');
        }
        final id = row['entityId'].toString();
        // The append-only activity ID makes retries idempotent. Mutable entities
        // compare client timestamps and retain tombstones for deletions.
        final doc = firestore.doc('users/$uid/$kind/$id');
        Map<String, dynamic>? remote;
        await firestore
            .runTransaction((tx) async {
              _ensureAccount(uid);
              final existing = await tx.get(doc);
              _ensureAccount(uid);
              final timestamp = row['updatedAt'].toString();
              final previous = existing.data();
              if (previous != null &&
                  (kind == 'progress' ||
                      (previous['clientUpdatedAt']?.toString() ?? '').compareTo(
                            timestamp,
                          ) >
                          0)) {
                remote = Map<String, dynamic>.from(previous['payload'] as Map);
                return;
              }
              tx.set(doc, {
                'payload': row['payload'],
                'clientUpdatedAt': timestamp,
                'syncedAt': FieldValue.serverTimestamp(),
              });
            })
            .timeout(_networkTimeout);
        if (user?.uid != uid) throw StateError('Account changed during sync.');
        if (remote != null) await repo.mergeCloudData(kind, id, remote!);
        await repo.acknowledgeSync([row['id'].toString()]);
      }
    }
    final prefs = await SharedPreferences.getInstance();
    _ensureAccount(uid);
    for (final kind in ['progress', 'bookmarks', 'notes', 'exam_history']) {
      final cursorKey = 'cloud_cursor_${uid}_$kind';
      final cursor = DateTime.tryParse(prefs.getString(cursorKey) ?? '');
      Query<Map<String, dynamic>> base = firestore
          .collection('users/$uid/$kind')
          .orderBy('syncedAt');
      if (cursor != null) {
        base = base.where(
          'syncedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(
            cursor.subtract(const Duration(seconds: 1)),
          ),
        );
      }
      DocumentSnapshot<Map<String, dynamic>>? after;
      DateTime? newest = cursor;
      while (true) {
        final query = after == null
            ? base.limit(200)
            : base.startAfterDocument(after).limit(200);
        final snapshot = await query
            .get(const GetOptions(source: Source.server))
            .timeout(_networkTimeout);
        for (final doc in snapshot.docs) {
          if (user?.uid != uid) {
            throw StateError('Account changed during sync.');
          }
          final data = doc.data();
          await repo.mergeCloudData(
            kind,
            doc.id,
            _plainMap(data['payload'] as Map),
          );
          final time = (data['syncedAt'] as Timestamp?)?.toDate();
          if (time != null && (newest == null || time.isAfter(newest))) {
            newest = time;
          }
        }
        if (snapshot.docs.length < 200) break;
        after = snapshot.docs.last;
      }
      if (newest != null) {
        await prefs.setString(cursorKey, newest.toUtc().toIso8601String());
      }
    }
    final profile = await firestore
        .doc('users/$uid')
        .get(const GetOptions(source: Source.server))
        .timeout(_networkTimeout);
    _ensureAccount(uid);
    final settings = profile.data()?['settings'];
    if (settings is Map) {
      final safe = AccountPreferences.sanitize(settings);
      for (final entry in safe.entries) {
        _ensureAccount(uid);
        final pending = AccountPreferences.sanitize(
          jsonDecode(prefs.getString('pending_profile_$uid') ?? '{}') as Map,
        );
        // A preference changed while this sync was downloading. Its durable
        // local value wins until the queued profile flush reaches the server.
        if (pending.containsKey(entry.key)) continue;
        switch (entry.value) {
          case String v:
            await prefs.setString(entry.key.toString(), v);
          case bool v:
            await prefs.setBool(entry.key.toString(), v);
          case int v:
            await prefs.setInt(entry.key.toString(), v);
        }
      }
      if (safe['analytics'] is bool) {
        _ensureAccount(uid);
        await setDiagnosticsEnabled(prefs.getBool('analytics') ?? false);
      }
    }
  }

  static const profileKeys = AccountPreferences.keys;
  Future<void> saveProfile(Map<String, dynamic> settings) async {
    final uid = await queueProfile(settings);
    await flushQueuedProfile(uid);
  }

  /// Capture the account before awaiting and persist its latest settings
  /// without waiting behind a sync operation or any network request.
  Future<String> queueProfile(Map<String, dynamic> settings) async {
    final uid = _uid();
    final safe = AccountPreferences.sanitize(settings, strict: true);
    await _profileQueue.stage(
      uid,
      safe,
      isCurrentAccount: () => user?.uid == uid,
    );
    _ensureAccount(uid);
    if (safe.containsKey('analytics')) {
      await setDiagnosticsEnabled(safe['analytics'] == true);
      _ensureAccount(uid);
    }
    return uid;
  }

  /// Flush the durable current snapshot rather than re-merging a payload that
  /// may have spent time queued behind older network operations.
  Future<void> flushQueuedProfile(String expectedUid) =>
      _accountOperations.run(() async {
        _ensureAccount(expectedUid);
        await _flushProfile(expectedUid);
      });

  Future<void> _flushProfile(String uid) async {
    if (user?.uid != uid) {
      throw StateError('Account changed during preference sync.');
    }
    final prefs = await SharedPreferences.getInstance();
    _ensureAccount(uid);
    final matchingUser = user!;
    final key = 'pending_profile_$uid';
    final raw = prefs.getString(key);
    if (raw == null) return;
    final safe = AccountPreferences.sanitize(jsonDecode(raw) as Map);
    if (safe['name'] is String) {
      final name = (safe['name'] as String).trim();
      if (name.isEmpty || name.length > 80) {
        throw StateError('Enter a name with 1–80 characters.');
      }
      if (matchingUser.displayName != name) {
        await matchingUser.updateDisplayName(name);
      }
      _ensureAccount(uid);
    }
    final doc = firestore.doc('users/$uid');
    await firestore
        .runTransaction((tx) async {
          _ensureAccount(uid);
          final existing = await tx.get(doc);
          _ensureAccount(uid);
          final merged = <String, dynamic>{
            ...AccountPreferences.sanitize(
              existing.data()?['settings'] as Map? ?? {},
            ),
            ...safe,
          };
          tx.set(doc, {
            'displayName': boundedProfileDisplayName(matchingUser.displayName),
            'settings': merged,
            'updatedAt': FieldValue.serverTimestamp(),
            if (!existing.exists) 'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        })
        .timeout(_networkTimeout);
    _ensureAccount(uid);
    if (prefs.getString(key) == raw) await prefs.remove(key);
  }

  Future<void> setDiagnosticsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('analytics', enabled);
    if (!configured) return;
    await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);
    if (!kIsWeb) {
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
        enabled,
      );
    }
  }

  Future<void> recordFailure(
    String operation,
    Object error,
    StackTrace stack, {
    bool fatal = false,
  }) async {
    if (!configured || kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('analytics') != true) return;
    if (!{
      'flutter',
      'async',
      'sync',
      'package_import',
      'package_download',
    }.contains(operation)) {
      return;
    }
    final code = error is FirebaseException
        ? error.code
        : error.runtimeType.toString();
    try {
      await FirebaseCrashlytics.instance.recordError(
        StateError('Michi $operation failed ($code)'),
        stack,
        fatal: fatal,
        printDetails: false,
      );
    } catch (_) {
      /* Diagnostics never prevent study or recovery. */
    }
  }

  Future<void> _syncPackages(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'synced_packages_$uid';
    final previous = Map<String, dynamic>.from(
      jsonDecode(prefs.getString(key) ?? '{}') as Map,
    );
    final installed = await repo.installedPackages();
    final present = <String>{};
    for (final pack in installed) {
      if (user?.uid != uid) {
        throw StateError('Account changed during package sync.');
      }
      if (pack.manifest.filePath.startsWith('content/')) continue;
      present.add(pack.manifest.id);
      if (previous[pack.manifest.id] == pack.manifest.version) continue;
      await firestore
          .doc('users/$uid/packages/${pack.manifest.id}')
          .set({
            'payload': {
              ...pack.manifest.toJson(),
              'downloadedAt': pack.downloadedAt.toUtc().toIso8601String(),
              'deleted': false,
            },
            'clientUpdatedAt': pack.downloadedAt.toUtc().toIso8601String(),
            'syncedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_networkTimeout);
      _ensureAccount(uid);
      previous[pack.manifest.id] = pack.manifest.version;
      await prefs.setString(key, jsonEncode(previous));
    }
    for (final id in previous.keys.toList()) {
      if (present.contains(id)) continue;
      await firestore
          .doc('users/$uid/packages/$id')
          .set({
            'payload': {'id': id, 'deleted': true},
            'clientUpdatedAt': DateTime.now().toUtc().toIso8601String(),
            'syncedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_networkTimeout);
      _ensureAccount(uid);
      previous.remove(id);
      await prefs.setString(key, jsonEncode(previous));
    }
  }

  Future<List<PackageManifest>> manifests() async {
    if (!remoteQuestionContentEnabled) return const [];
    final docs = await _published('content_manifests');
    return docs.map(PackageManifest.fromJson).toList();
  }

  Future<void> downloadPackage(
    PackageManifest manifest, {
    void Function(double)? onProgress,
  }) async {
    _requireRemoteQuestionContent();
    if (!manifest.published ||
        manifest.fileSize <= 0 ||
        manifest.fileSize > 32 * 1024 * 1024 ||
        !manifest.filePath.startsWith(
          'packages/${manifest.id}/${manifest.version}/',
        )) {
      throw StateError(
        'This content package has invalid publication metadata.',
      );
    }
    final bytes = await downloadStoragePackage(
      FirebaseStorage.instance.ref(manifest.filePath),
      32 * 1024 * 1024,
      onProgress == null ? null : (progress) => onProgress(progress * .65),
    );
    if (bytes.length != manifest.fileSize ||
        sha256.convert(bytes).toString() != manifest.checksum) {
      throw StateError(
        'Package verification failed. The installed content remains intact.',
      );
    }
    try {
      final validated = await compute(decodeContentPack, <String, dynamic>{
        'bytes': bytes,
        'manifest': manifest.toJson(),
      });
      final media = await cachePackageMedia(
        validated.questions,
        readCached: repo.readMedia,
        saveCached: repo.saveMedia,
        download: (path, maxBytes) async {
          final data = await FirebaseStorage.instance
              .ref(path)
              .getData(maxBytes);
          if (data == null) {
            throw StateError('A package media file is missing.');
          }
          return data;
        },
        onProgress: onProgress == null
            ? null
            : (progress) => onProgress(.65 + progress * .30),
      );
      onProgress?.call(.95);
      await repo.importPack(bytes, manifest);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'package_media_${manifest.id}',
        jsonEncode({
          'version': manifest.version,
          'assets': media.assets,
          'bytes': media.bytes,
          'cachedAt': DateTime.now().toUtc().toIso8601String(),
        }),
      );
      onProgress?.call(1);
    } catch (error, stack) {
      unawaited(recordFailure('package_import', error, stack));
      rethrow;
    }
    await event('content_pack_downloaded', {
      'package_id': manifest.id,
      'version': manifest.version,
    });
  }

  Future<List<Map<String, dynamic>>> _published(String collection) async {
    _requireConfigured();
    final docs = await firestore
        .collection(collection)
        .where('isPublished', isEqualTo: true)
        .limit(200)
        .get(const GetOptions(source: Source.server))
        .timeout(_networkTimeout);
    return docs.docs
        .map((doc) => {'id': doc.id, ..._plainMap(doc.data())})
        .toList();
  }

  Future<List<Map<String, dynamic>>> sources() =>
      _published('official_sources');
  Future<List<Map<String, dynamic>>> sswFields() => _published('ssw_fields');
  Future<List<Map<String, dynamic>>> announcements() =>
      _published('announcements');
  Future<List<Map<String, dynamic>>> examConfigs() =>
      _published('exam_configs');
  Future<List<Map<String, dynamic>>> schedules() =>
      _published('exam_schedules');
  Future<Map<String, dynamic>> remoteExamConfig(String examId) async {
    _requireConfigured();
    final docs = await firestore
        .doc('exam_configs/$examId')
        .get(const GetOptions(source: Source.server))
        .timeout(_networkTimeout);
    final result = docs.data()?['isPublished'] == true
        ? _plainMap(docs.data()!)
        : <String, dynamic>{};
    try {
      final timing = jsonDecode(
        FirebaseRemoteConfig.instance.getString('exam_timing_json'),
      ) as Map;
      if (timing[examId] is Map) {
        result.addAll(Map<String, dynamic>.from(timing[examId] as Map));
      }
    } catch (_) {
      /* Invalid remote JSON cannot replace verified config. */
    }
    return result;
  }

  Future<void> reportQuestion(
    String questionId,
    String reason,
    String details,
  ) async {
    final uid = _uid();
    if (details.length > 2000) {
      throw StateError('Use at most 2,000 characters for the report.');
    }
    await firestore.collection('question_reports').add({
      'uid': uid,
      'questionId': questionId,
      'reason': reason.toLowerCase(),
      'details': details,
      'status': 'Open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<List<Map<String, dynamic>>> leaderboard() async {
    _uid();
    final now = DateTime.now().toUtc();
    final monday = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final week = monday.toIso8601String().substring(0, 10);
    final docs = await firestore
        .collection('leaderboards/$week/entries')
        .orderBy('score', descending: true)
        .limit(50)
        .get();
    return docs.docs.map((doc) => _plainMap(doc.data())).toList();
  }

  Future<void> configureNotifications({
    required bool content,
    required bool exam,
    required bool study,
  }) async {
    final uid = _uid();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notificationContent', content);
    await prefs.setBool('notificationExam', exam);
    await prefs.setBool('notificationStudy', study);
    if (!content && !exam && !study) {
      await _removeDevice();
      return;
    }
    final permission = await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    _ensureAccount(uid);
    if (permission.authorizationStatus != AuthorizationStatus.authorized &&
        permission.authorizationStatus != AuthorizationStatus.provisional) {
      throw StateError(
        'Notifications are disabled in device settings. Your preferences have been saved.',
      );
    }
    await FirebaseMessaging.instance.setAutoInitEnabled(true);
    final token = await FirebaseMessaging.instance.getToken().timeout(
      _networkTimeout,
    );
    _ensureAccount(uid);
    if (token != null) await _saveDevice(token, uid);
    await _tokenSubscription?.cancel();
    _tokenSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((
      value,
    ) {
      unawaited(_saveDevice(value, uid).catchError((_) {}));
    });
  }

  Future<void> _saveDevice(String token, String uid) =>
      _accountOperations.run(() => _writeDevice(token, uid));

  Future<void> _writeDevice(String token, String uid) async {
    _ensureAccount(uid);
    final prefs = await SharedPreferences.getInstance();
    final topics = [
      if (prefs.getBool('notificationContent') ?? false) 'content',
      if (prefs.getBool('notificationExam') ?? false) 'exam',
      if (prefs.getBool('notificationStudy') ?? false) 'study',
    ];
    if (topics.isEmpty) return;
    final id = sha256.convert(utf8.encode(token)).toString();
    await firestore
        .doc('users/$uid/devices/$id')
        .set({
          'token': token,
          'topics': topics,
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(_networkTimeout);
    _ensureAccount(uid);
    await prefs.setString('notification_device_id', id);
  }

  Future<void> _removeDevice() async {
    await _tokenSubscription?.cancel();
    _tokenSubscription = null;
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString('notification_device_id');
    try {
      if (user != null && id != null) {
        await firestore
            .doc('users/${user!.uid}/devices/$id')
            .delete()
            .timeout(_networkTimeout);
      }
    } finally {
      await prefs.remove('notification_device_id');
      if (!kIsWeb && configured) {
        await FirebaseMessaging.instance.setAutoInitEnabled(false);
        await FirebaseMessaging.instance.deleteToken().timeout(_networkTimeout);
      }
    }
  }

  Future<void> event(String name, [Map<String, Object>? parameters]) async {
    if (!configured) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('analytics') != true) return;
    const events = {
      'app_open',
      'exam_selected',
      'lesson_started',
      'lesson_completed',
      'question_answered',
      'mock_started',
      'mock_completed',
      'content_pack_downloaded',
      'daily_goal_completed',
      'subscription_screen_viewed',
    };
    const keys = {
      'exam',
      'level',
      'category',
      'question_type',
      'correct',
      'duration_seconds',
      'package_id',
      'version',
    };
    if (!events.contains(name)) return;
    final filtered = <String, Object>{};
    for (final entry in (parameters ?? {}).entries) {
      if (keys.contains(entry.key)) {
        filtered[entry.key] = entry.value is bool
            ? (entry.value == true ? 1 : 0)
            : entry.value;
      }
    }
    await FirebaseAnalytics.instance.logEvent(name: name, parameters: filtered);
  }

  static Map<String, dynamic> _plainMap(Map map) =>
      map.map((key, value) => MapEntry(key.toString(), _plain(value)));
  static dynamic _plain(dynamic value) {
    if (value is Timestamp) return value.toDate().toUtc().toIso8601String();
    if (value is Map) return _plainMap(value);
    if (value is List) return value.map(_plain).toList();
    return value;
  }
}
