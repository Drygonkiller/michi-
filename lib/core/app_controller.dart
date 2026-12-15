import 'dart:async';
import 'dart:convert';

import 'package:firebase_storage/firebase_storage.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase/firebase_gateway.dart';
import 'models.dart';
import 'study_repository.dart';
import 'l10n.dart';
import 'reminder_service.dart';
import 'internet_access.dart';
import 'hosted_media.dart';

final appProvider = ChangeNotifierProvider<AppController>(
  (ref) => throw StateError('AppController must be initialized'),
);

class AppController extends ChangeNotifier {
  AppController(
    this.repo,
    this.gateway,
    this.prefs, {
    this.requireInternet = false,
    this.useBundledQuestions = false,
    InternetAccess? internetAccess,
  }) : assert(!requireInternet || !useBundledQuestions),
       _internet = internetAccess;
  final StudyRepository repo;
  final FirebaseGateway gateway;
  final SharedPreferences prefs;

  /// The former online-library entry point still supports its explicit mode.
  final bool requireInternet;
  final bool useBundledQuestions;
  bool get _monitorsConnectivity => requireInternet || useBundledQuestions;
  InternetAccess? _internet;
  bool _internetListening = false, _libraryReady = false;
  bool _disposed = false, _onlinePaused = false;
  bool onlineLibraryLoading = false, onlineLibraryFailed = false;
  int onlineLibraryRevision = 0, onlineQuestionCount = 0, _onlineEpoch = 0;
  bool onlineUpdateDeferred = false;
  Future<void>? _onlineActivation;
  int? _onlineActivationEpoch;
  Timer? _onlineLibraryRetry;
  int _onlineLibraryRetryAttempt = 0;
  static const _onlineLibraryRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 8),
  ];
  Timer? _cloudInitializationRetry;
  int _cloudInitializationRetryAttempt = 0;
  bool _cloudInitializationAwaitingReconnect = false;
  static const _cloudInitializationRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 8),
  ];
  bool get onlineReady =>
      !requireInternet || (_internet?.online == true && _libraryReady);
  bool get networkAvailable =>
      useBundledQuestions ? _internet?.online == true : onlineReady;
  bool get checkingInternet =>
      cloudBusy ||
      onlineLibraryLoading ||
      _internet?.status == InternetStatus.checking;
  StudyStats? stats;
  int _statsRefreshEpoch = 0;
  Map<String, dynamic> catalog = {};
  String? cloudError;
  bool cloudBusy = false;
  bool cloudReachable = false;
  bool _catalogRefreshing = false;
  StreamSubscription<dynamic>? _authSubscription;
  String? _activeAccountUid;
  final _reminders = ReminderService();

  bool get onboarded => prefs.getBool('onboarded') ?? false;
  String get exam => prefs.getString('exam') ?? 'jlpt';
  String get level => prefs.getString('level') ?? 'N5';
  String get fieldId => prefs.getString('fieldId') ?? 'food-service';
  String get language => prefs.getString('language') ?? 'en';
  String get explanationLanguage =>
      prefs.getString('explanationLanguage') ?? language;
  String get name =>
      prefs.getString('name') ?? gateway.user?.displayName ?? t('Learner');
  int get goal => prefs.getInt('goal') ?? 20;
  String get furigana => prefs.getString('furigana') ?? 'Learning mode';
  bool get translations => prefs.getBool('translations') ?? true;
  bool get romaji => prefs.getBool('romaji') ?? false;
  bool get analytics => prefs.getBool('analytics') ?? false;
  DateTime? get examDate =>
      DateTime.tryParse(prefs.getString('examDate') ?? '');
  ThemeMode get themeMode => switch (prefs.getString('theme')) {
    'Dark' => ThemeMode.dark,
    'Light' => ThemeMode.light,
    _ => ThemeMode.system,
  };
  String t(String value) => AppStrings(language).get(value);
  String tf(String value, Map<String, Object> parameters) =>
      AppStrings(language).format(value, parameters);
  String get target =>
      '${examLabelLocal(exam)}${exam == 'jlpt' ? ' $level' : ''}';
  List<Map<String, dynamic>> items(String key) => (catalog[key] as List? ?? [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  Future<void> load() async {
    catalog = requireInternet
        ? {}
        : jsonDecode(await rootBundle.loadString('assets/content/catalog.json'))
              as Map<String, dynamic>;
    final cached = prefs.getString('onlineCatalog');
    if (!requireInternet && !useBundledQuestions && cached != null) {
      try {
        final metadata = jsonDecode(cached) as Map;
        for (final key in ['sswFields', 'sources', 'examConfigs']) {
          if (metadata[key] is List) catalog[key] = metadata[key];
        }
      } catch (_) {
        await prefs.remove('onlineCatalog');
      }
    }
    await refresh();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final epoch = ++_statsRefreshEpoch;
    final updatedStats = await repo.stats();
    if (_disposed || epoch != _statsRefreshEpoch) return;
    stats = updatedStats;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> refreshOnlineCatalog({bool force = false}) async {
    if (requireInternet) {
      return; // The complete server library owns its catalog.
    }
    if (useBundledQuestions) return;
    if (!gateway.configured || _catalogRefreshing) return;
    final last = DateTime.tryParse(prefs.getString('catalogFetchedAt') ?? '');
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < const Duration(hours: 1)) {
      return;
    }
    _catalogRefreshing = true;
    try {
      final values = await Future.wait([
        gateway.sswFields(),
        gateway.sources(),
        gateway.examConfigs(),
      ]).timeout(const Duration(seconds: 12));
      final metadata = <String, dynamic>{};
      for (var i = 0; i < values.length; i++) {
        final key = ['sswFields', 'sources', 'examConfigs'][i];
        if (values[i].isNotEmpty) {
          catalog[key] = values[i];
          metadata[key] = values[i];
        }
      }
      // Keep the last successful catalog so a network failure never empties study paths.
      if (metadata.isNotEmpty) {
        await prefs.setString(
          'onlineCatalog',
          jsonEncode({
            for (final key in ['sswFields', 'sources', 'examConfigs'])
              key: catalog[key],
          }),
        );
      }
      await prefs.setString(
        'catalogFetchedAt',
        DateTime.now().toIso8601String(),
      );
      cloudReachable = true;
      if (cloudError ==
          'You are offline or the study catalog is unavailable. Downloaded lessons are still available.') {
        cloudError = null;
      }
      final selected = items('sswFields')
          .where((f) => f['id'] == fieldId && f['enabled'] != false);
      if (selected.isEmpty) {
        final active = items('sswFields')
            .where((f) => f['enabled'] != false)
            .firstOrNull;
        if (active != null) {
          await prefs.setString('fieldId', active['id'] as String);
        }
      }
    } catch (_) {
      cloudReachable = false;
      cloudError = 'You are offline or the study catalog is unavailable. Downloaded lessons are still available.';
    } finally {
      _catalogRefreshing = false;
      notifyListeners();
    }
  }

  Future<Uint8List> media(String path) async {
    if (isBundledStudyMedia(path)) {
      final data = await rootBundle.load(path);
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    final cached = await repo.readMedia(path);
    if (cached != null) return cached;
    if (useBundledQuestions) {
      throw StateError(
        'This recording or image is unavailable on this device.',
      );
    }
    if (isMichiHostedMedia(path)) {
      final bytes = await fetchMichiHostedMedia(path);
      await repo.saveMedia(path, bytes);
      return bytes;
    }
    if (!gateway.configured) {
      throw StateError(
        'Media is not downloaded. Connect and download this pack first.',
      );
    }
    if (!(path.startsWith('media/') || path.startsWith('packages/'))) {
      throw StateError('Only bundled or Firebase Storage media is supported.');
    }
    final bytes = await FirebaseStorage.instance
        .ref(path)
        .getData(32 * 1024 * 1024);
    if (bytes == null) throw StateError('The media file is missing.');
    await repo.saveMedia(path, bytes);
    return bytes;
  }

  Future<void> connectCloud() async {
    if (_disposed || cloudBusy || (_monitorsConnectivity && _onlinePaused)) {
      return;
    }
    _cancelCloudInitializationRetry();
    cloudBusy = true;
    notifyListeners();
    Future<void>? checkingConnection;
    try {
      if (_monitorsConnectivity) {
        // Keep monitoring a verified connection even when SDK initialization
        // fails before the study library can start. A later reconnect can then
        // recover without requiring an app restart or a manual Retry tap.
        _prepareInternet();
        checkingConnection = _internet!.start();
      }
      await gateway.initialize();
      if (_disposed) return;
      cloudError = gateway.initializationError;
      if (gateway.configured) {
        _cancelCloudInitializationRetry(resetAttempts: true);
        _cloudInitializationAwaitingReconnect = false;
        if (!requireInternet && !useBundledQuestions) {
          unawaited(refreshOnlineCatalog(force: true));
        }
        _activeAccountUid = gateway.user?.uid;
        _authSubscription ??= gateway.authChanges.listen((_) {
          final uid = gateway.user?.uid;
          if (_activeAccountUid != null && uid != _activeAccountUid) {
            unawaited(_reminders.cancel().catchError((_) {}));
          }
          _activeAccountUid = uid;
          notifyListeners();
          if (gateway.user != null && onlineReady) unawaited(sync());
        });
        if (requireInternet && !_onlinePaused) {
          await checkingConnection;
          if (!_onlinePaused && _internet!.online) {
            await _activateOnlineLibrary();
          }
        } else if (useBundledQuestions) {
          await checkingConnection;
          if (gateway.user != null) unawaited(sync());
        }
      }
    } catch (e) {
      cloudError = e.toString();
    } finally {
      // The probe has its own bounded waits. Wait for its result before deciding
      // whether an automatic initialization retry has a verified connection.
      try {
        await checkingConnection;
      } catch (_) {
        /* A failed connectivity check keeps the online gate closed. */
      }
      cloudBusy = false;
      notifyListeners();
      if (!gateway.configured) _scheduleCloudInitializationRetry();
    }
  }

  void _cancelCloudInitializationRetry({bool resetAttempts = false}) {
    _cloudInitializationRetry?.cancel();
    _cloudInitializationRetry = null;
    if (resetAttempts) _cloudInitializationRetryAttempt = 0;
  }

  void _scheduleCloudInitializationRetry() {
    if (_disposed ||
        !_monitorsConnectivity ||
        _onlinePaused ||
        cloudBusy ||
        gateway.configured ||
        _internet?.online != true ||
        _cloudInitializationRetry != null ||
        _cloudInitializationRetryAttempt >=
            _cloudInitializationRetryDelays.length) {
      return;
    }
    final delay =
        _cloudInitializationRetryDelays[_cloudInitializationRetryAttempt++];
    _cloudInitializationRetry = Timer(delay, () {
      _cloudInitializationRetry = null;
      if (!_disposed &&
          !_onlinePaused &&
          _internet?.online == true &&
          !gateway.configured) {
        unawaited(connectCloud());
      }
    });
  }

  void _internetChanged() {
    if (_disposed) return;
    if (_onlinePaused || _internet?.online != true) {
      if (_internet?.status == InternetStatus.offline) {
        _cloudInitializationAwaitingReconnect = true;
      }
      _cancelCloudInitializationRetry();
      _onlineEpoch++;
      _cancelOnlineLibraryRetry(resetAttempts: true);
      _libraryReady = false;
      cloudReachable = false;
      notifyListeners();
    } else if (!gateway.configured) {
      if (_cloudInitializationAwaitingReconnect) {
        _cloudInitializationAwaitingReconnect = false;
        _cancelCloudInitializationRetry(resetAttempts: true);
      }
      _scheduleCloudInitializationRetry();
      if (useBundledQuestions) notifyListeners();
    } else if (useBundledQuestions) {
      notifyListeners();
      if (!cloudBusy) unawaited(sync());
    } else if (!_libraryReady) {
      unawaited(_activateOnlineLibrary());
    }
  }

  void _prepareInternet() {
    _internet ??= InternetAccess();
    if (!_internetListening) {
      _internetListening = true;
      _internet!.addListener(_internetChanged);
    }
  }

  Future<void> _activateOnlineLibrary() {
    if (_disposed || _onlinePaused) return Future<void>.value();
    final active = _onlineActivation;
    if (active != null) return active;
    _onlineActivationEpoch = _onlineEpoch;
    return _onlineActivation = _loadOnlineLibrary();
  }

  void _cancelOnlineLibraryRetry({bool resetAttempts = false}) {
    _onlineLibraryRetry?.cancel();
    _onlineLibraryRetry = null;
    if (resetAttempts) _onlineLibraryRetryAttempt = 0;
  }

  void _scheduleOnlineLibraryRetry(int epoch) {
    if (_disposed ||
        _onlinePaused ||
        epoch != _onlineEpoch ||
        _internet?.online != true ||
        _libraryReady ||
        _onlineActivation != null ||
        _onlineLibraryRetry != null ||
        _onlineLibraryRetryAttempt >= _onlineLibraryRetryDelays.length) {
      return;
    }
    final delay = _onlineLibraryRetryDelays[_onlineLibraryRetryAttempt++];
    _onlineLibraryRetry = Timer(delay, () {
      _onlineLibraryRetry = null;
      if (!_disposed &&
          !_onlinePaused &&
          epoch == _onlineEpoch &&
          _internet?.online == true &&
          !_libraryReady) {
        unawaited(_activateOnlineLibrary());
      }
    });
  }

  Future<void> _loadOnlineLibrary() async {
    final epoch = _onlineEpoch;
    onlineLibraryLoading = true;
    onlineLibraryFailed = false;
    notifyListeners();
    try {
      final receipt = await gateway.loadOnlineLibrary();
      if (_disposed ||
          _onlinePaused ||
          epoch != _onlineEpoch ||
          _internet?.online != true) {
        return;
      }
      catalog = receipt.catalog;
      onlineLibraryRevision = receipt.revision;
      onlineQuestionCount = receipt.questionCount;
      onlineUpdateDeferred = receipt.updateDeferred;
      _libraryReady = true;
      _cancelOnlineLibraryRetry(resetAttempts: true);
      cloudReachable = true;
      cloudError = null;
      await refresh();
      if (!_disposed && gateway.user != null) unawaited(sync());
    } catch (_) {
      if (epoch == _onlineEpoch) {
        _libraryReady = false;
        onlineLibraryFailed = true;
        cloudReachable = false;
      }
    } finally {
      onlineLibraryLoading = false;
      // Clear before retrying a stale activation after a connectivity change.
      _onlineActivation = null;
      notifyListeners();
      if (!_disposed &&
          !_onlinePaused &&
          epoch != _onlineEpoch &&
          _internet?.online == true) {
        unawaited(_activateOnlineLibrary());
      } else if (onlineLibraryFailed) {
        // A failed Firestore fetch can recover while the HTTPS health probe
        // remains online and therefore emits no new connectivity event.
        _scheduleOnlineLibraryRetry(epoch);
      }
    }
  }

  Future<void> retryOnlineAccess() async {
    if (_disposed || _onlinePaused || !requireInternet) return;
    _cancelCloudInitializationRetry(resetAttempts: true);
    if (!gateway.configured) {
      await connectCloud();
      return;
    }
    _onlineEpoch++;
    _cancelOnlineLibraryRetry(resetAttempts: true);
    _libraryReady = false;
    onlineLibraryFailed = false;
    notifyListeners();
    _prepareInternet();
    await _internet!.start();
    if (_internet!.online) {
      // A manual retry invalidates a pending result, but waits for its request
      // to finish before starting the fresh activation for this connection.
      final active = _onlineActivation;
      final activeIsStale = _onlineActivationEpoch != _onlineEpoch;
      await active;
      if (!_disposed &&
          !_onlinePaused &&
          _internet!.online &&
          !_libraryReady &&
          (active == null || activeIsStale)) {
        await _activateOnlineLibrary();
      }
    }
  }

  Future<bool> requireOnlineAccess() async {
    if (_disposed || _onlinePaused) return false;
    if (!requireInternet) return true;
    if (_internet == null || !await _internet!.check()) return false;
    return onlineReady;
  }

  void pauseOnlineAccess() {
    if (!_monitorsConnectivity || _disposed) return;
    _onlinePaused = true;
    _cancelCloudInitializationRetry(resetAttempts: true);
    _onlineEpoch++;
    _cancelOnlineLibraryRetry(resetAttempts: true);
    _libraryReady = false;
    cloudReachable = false;
    _internet?.pause();
    notifyListeners();
  }

  Future<void> resumeOnlineAccess() async {
    if (_disposed || !_monitorsConnectivity) return;
    _onlinePaused = false;
    _cancelCloudInitializationRetry(resetAttempts: true);
    if (!gateway.configured) {
      await connectCloud();
    } else {
      _prepareInternet();
      await _internet!.start();
      if (requireInternet && _internet?.online == true) {
        await _activateOnlineLibrary();
      }
    }
    if (useBundledQuestions) await refresh();
  }

  Future<void> sync() async {
    if (_disposed || !networkAvailable) return;
    if (!gateway.configured || gateway.user == null) return;
    try {
      await gateway.sync();
      cloudReachable = !useBundledQuestions || networkAvailable;
      cloudError = null;
      await refresh();
    } catch (e) {
      cloudReachable = false;
      cloudError = 'Cloud sync is unavailable. Your study activity is saved on this device.';
      notifyListeners();
    }
  }

  Future<void> set(String key, Object value) async {
    final uid = gateway.user?.uid;
    switch (value) {
      case String v:
        await prefs.setString(key, v);
      case int v:
        await prefs.setInt(key, v);
      case bool v:
        await prefs.setBool(key, v);
    }
    notifyListeners();
    if (!_disposed &&
        gateway.configured &&
        uid != null &&
        gateway.user?.uid == uid) {
      try {
        final queuedUid = await gateway.queueProfile({key: value});
        if (!_disposed && queuedUid == uid && gateway.user?.uid == uid) {
          unawaited(_flushPreferenceToCloud(uid));
        }
      } catch (_) {
        _preferenceSyncFailed(uid);
      }
    }
  }

  void _preferenceSyncFailed(String uid) {
    if (_disposed || gateway.user?.uid != uid) return;
    cloudError = 'Preferences saved locally. Cloud sync will retry later.';
    notifyListeners();
  }

  Future<void> _flushPreferenceToCloud(String uid) async {
    if (_disposed || gateway.user?.uid != uid) return;
    try {
      await gateway.flushQueuedProfile(uid);
    } catch (_) {
      _preferenceSyncFailed(uid);
    }
  }

  Future<void> finishOnboarding({
    required String exam,
    required String level,
    required String language,
    required int goal,
    DateTime? date,
  }) async {
    await prefs.setString('exam', exam);
    await prefs.setString('level', level);
    await prefs.setString('language', language);
    await prefs.setInt('goal', goal);
    if (date != null) await prefs.setString('examDate', date.toIso8601String());
    await prefs.setBool('onboarded', true);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelCloudInitializationRetry();
    _authSubscription?.cancel();
    _onlineEpoch++;
    _cancelOnlineLibraryRetry();
    _internet?.removeListener(_internetChanged);
    _internet?.dispose();
    super.dispose();
  }
}

bool isBundledStudyMedia(String path) =>
    path.startsWith('assets/') || path.startsWith('content/');

String examLabelLocal(String value) => switch (value) {
  'jlpt' => 'JLPT',
  'jpt' => 'JPT',
  'jft' => 'JFT-Basic',
  'ssw' => 'SSW',
  _ => value,
};
