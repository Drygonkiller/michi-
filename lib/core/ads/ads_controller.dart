import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Browser previews and isolated study tests do not contact advertising SDKs.
/// The native bootstrap explicitly overrides this provider.
final adsProvider = ChangeNotifierProvider<AdsController>(
  (ref) => AdsController(),
);

class AdMobConfig {
  const AdMobConfig._({
    required this.bannerUnitId,
    required this.testing,
    required this.usingOwnUnit,
    required this.testDeviceIds,
  });

  static const androidBannerUnit = 'ca-app-pub-2899987990324695/9049030985';
  static const sampleBanner = 'ca-app-pub-3940256099942544/9214589741';

  factory AdMobConfig.fromEnvironment() => AdMobConfig.forBuild(
    releaseMode: kReleaseMode,
    useOwnUnit: const bool.fromEnvironment('MICHI_ADMOB_USE_OWN_UNIT'),
    testDeviceIds: const String.fromEnvironment('MICHI_ADMOB_TEST_DEVICE_IDS'),
  );

  /// A debug build cannot request the owner's unit without registered test
  /// devices. Release builds never retain developer test-device settings.
  @visibleForTesting
  factory AdMobConfig.forBuild({
    required bool releaseMode,
    bool useOwnUnit = false,
    String testDeviceIds = '',
  }) {
    if (releaseMode) {
      return const AdMobConfig._(
        bannerUnitId: androidBannerUnit,
        testing: false,
        usingOwnUnit: true,
        testDeviceIds: [],
      );
    }
    final values = testDeviceIds.split(',').map((id) => id.trim()).toList();
    final valid =
        values.isNotEmpty &&
        values.every((id) => RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(id));
    final ownUnit = useOwnUnit && valid;
    return AdMobConfig._(
      bannerUnitId: ownUnit ? androidBannerUnit : sampleBanner,
      testing: true,
      usingOwnUnit: ownUnit,
      testDeviceIds: ownUnit
          ? List.unmodifiable(values.map((id) => id.toUpperCase()).toSet())
          : const [],
    );
  }

  final String bannerUnitId;
  final bool testing;
  final bool usingOwnUnit;
  final List<String> testDeviceIds;

  String get modeLabel =>
      usingOwnUnit ? (testing ? 'own test' : 'own live') : 'sample';
}

/// The consent boundary is injectable without invoking any platform channel.
abstract class AdsBackend {
  Future<void> requestConsentInfoUpdate();
  Future<void> loadAndShowConsentFormIfRequired();
  Future<bool> canRequestAds();
  Future<bool> privacyOptionsRequired();
  Future<void> configureRequest(AdMobConfig config);
  Future<void> initialize();
  Future<void> showPrivacyOptionsForm();
}

class MobileAdsBackend implements AdsBackend {
  @override
  Future<void> requestConsentInfoUpdate() {
    final result = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () {
        if (!result.isCompleted) result.complete();
      },
      (error) {
        if (!result.isCompleted) result.completeError(error);
      },
    );
    return result.future;
  }

  @override
  Future<void> loadAndShowConsentFormIfRequired() async {
    FormError? failure;
    await ConsentForm.loadAndShowConsentFormIfRequired((error) {
      failure = error;
    });
    if (failure != null) throw failure!;
  }

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> configureRequest(AdMobConfig config) =>
      MobileAds.instance.updateRequestConfiguration(
        RequestConfiguration(
          maxAdContentRating: MaxAdContentRating.g,
          testDeviceIds: config.testDeviceIds,
        ),
      );

  @override
  Future<void> initialize() async {
    await MobileAds.instance.initialize();
  }

  @override
  Future<void> showPrivacyOptionsForm() async {
    FormError? failure;
    await ConsentForm.showPrivacyOptionsForm((error) {
      failure = error;
    });
    if (failure != null) throw failure!;
  }
}

enum _AdsPermissionResult { ready, blocked, retryableFailure }

class AdsController extends ChangeNotifier {
  AdsController({
    bool enabled = false,
    AdsBackend? backend,
    AdMobConfig? config,
    Duration operationTimeout = const Duration(seconds: 45),
    Duration retryDelay = const Duration(seconds: 30),
    int maxStartupAttempts = 3,
    DateTime Function()? now,
  }) : assert(operationTimeout > Duration.zero),
       assert(retryDelay > Duration.zero),
       assert(maxStartupAttempts > 0),
       enabled =
           enabled &&
           (backend != null ||
               (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)),
       _backend = backend ?? MobileAdsBackend(),
       config = config ?? AdMobConfig.fromEnvironment(),
       _operationTimeout = operationTimeout,
       _retryDelay = retryDelay,
       _maxStartupAttempts = maxStartupAttempts,
       _now = now ?? DateTime.now;

  final bool enabled;
  final AdsBackend _backend;
  final AdMobConfig config;
  final Duration _operationTimeout;
  final Duration _retryDelay;
  final int _maxStartupAttempts;
  final DateTime Function() _now;
  bool ready = false;
  bool busy = false;
  bool privacyOptionsRequired = false;
  String? error;
  bool _disposed = false;
  bool _sdkReady = false;
  Future<void>? _initialization;
  Future<void>? _consentUpdate;
  Future<void>? _privacyOperation;
  DateTime? _retryAfter;
  int _startupAttempts = 0;
  bool _retryableStartupFailure = false;

  bool get testing => config.testing;
  String get bannerUnitId => config.bannerUnitId;

  /// Successful and confirmed blocked decisions are retained for this launch.
  /// A later connection event may retry a transient failure after a cooldown,
  /// within a small launch budget. Concurrent callers always share the work.
  Future<void> initialize() {
    if (_disposed || !enabled) return Future<void>.value();
    final pending = _initialization;
    if (pending != null &&
        (busy ||
            !_retryableStartupFailure ||
            (_startupAttempts >= _maxStartupAttempts &&
                _consentUpdate == null) ||
            _now().isBefore(_retryAfter!))) {
      return pending;
    }
    final completion = Completer<void>();
    // Publish the shared operation before notifying busy listeners; a listener
    // may itself call initialize during that synchronous notification.
    _initialization = completion.future;
    // Waiting again for the same native update is not another SDK/network
    // attempt. Even the last permitted attempt may finish on a later event.
    if (_consentUpdate == null) _startupAttempts++;
    _retryableStartupFailure = false;
    _retryAfter = null;
    _initialize().then(
      completion.complete,
      onError: (Object failure, StackTrace stack) {
        completion.completeError(failure, stack);
      },
    );
    return completion.future;
  }

  Future<void> _initialize() async {
    busy = true;
    error = null;
    _notify();
    try {
      var updateFailed = false;
      var updateTimedOut = false;
      final update = _consentUpdate ??= Future<void>.sync(
        _backend.requestConsentInfoUpdate,
      );
      try {
        await update.timeout(
          _operationTimeout,
          onTimeout: () {
            updateTimedOut = true;
          },
        );
      } catch (e) {
        if (_disposed) return;
        if (identical(_consentUpdate, update)) _consentUpdate = null;
        updateFailed = true;
        error = 'Ads privacy could not be updated.';
        _logConsentError('consent update', e);
      }
      if (_disposed) return;
      if (updateTimedOut) {
        // Future.timeout does not cancel the native UMP update. Its eventual
        // result could change permission, so cached permission is insufficient
        // while it is still unresolved. Keep the shared future for a later
        // legitimate connection/resume event; late completion does no UI work.
        ready = false;
        error = 'Ads privacy could not be updated.';
        _recordStartupResult(_AdsPermissionResult.retryableFailure);
        debugPrint('MICHI_ADS consent update pending');
        return;
      }
      if (identical(_consentUpdate, update)) _consentUpdate = null;
      if (!updateFailed) {
        try {
          // This future includes user interaction. Never time out a visible
          // consent form or start another form while the user is choosing.
          await _backend.loadAndShowConsentFormIfRequired();
        } catch (e) {
          if (_disposed) return;
          error = 'Ads privacy could not be updated.';
          _logConsentError('consent form', e);
        }
      }
      if (_disposed) return;
      // UMP can retain valid permission from a previous session when its new
      // update/form fails. Only UMP's current answer can permit an SDK start.
      final result = await _resolvePermission();
      if (_disposed) return;
      _recordStartupResult(
        updateFailed && result == _AdsPermissionResult.blocked
            ? _AdsPermissionResult.retryableFailure
            : result,
      );
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  void _recordStartupResult(_AdsPermissionResult result) {
    _retryableStartupFailure = result == _AdsPermissionResult.retryableFailure;
    _retryAfter = _retryableStartupFailure ? _now().add(_retryDelay) : null;
  }

  Future<_AdsPermissionResult> _resolvePermission() async {
    bool allowed;
    try {
      allowed = await _backend.canRequestAds().timeout(_operationTimeout);
    } catch (_) {
      if (_disposed) return _AdsPermissionResult.blocked;
      ready = false;
      error = 'Ads privacy could not be checked.';
      debugPrint('MICHI_ADS consent error blocked');
      return _AdsPermissionResult.retryableFailure;
    }
    if (_disposed) return _AdsPermissionResult.blocked;
    try {
      final required = await _backend.privacyOptionsRequired().timeout(
        _operationTimeout,
      );
      if (_disposed) return _AdsPermissionResult.blocked;
      privacyOptionsRequired = required;
    } catch (_) {
      if (_disposed) return _AdsPermissionResult.blocked;
      // Keep an existing entry point available if its refresh fails.
      error ??= 'Ad privacy options are temporarily unavailable.';
    }
    if (!allowed) {
      ready = false;
      debugPrint('MICHI_ADS consent blocked');
      return _AdsPermissionResult.blocked;
    }
    debugPrint('MICHI_ADS consent allowed');
    try {
      if (!_sdkReady) {
        await _backend.configureRequest(config).timeout(_operationTimeout);
        if (_disposed) return _AdsPermissionResult.blocked;
        await _backend.initialize().timeout(_operationTimeout);
        if (_disposed) return _AdsPermissionResult.blocked;
        _sdkReady = true;
        debugPrint('MICHI_ADS initialized ${config.modeLabel}');
      }
      ready = true;
      return _AdsPermissionResult.ready;
    } catch (_) {
      if (_disposed) return _AdsPermissionResult.blocked;
      ready = false;
      error = 'Ads are temporarily unavailable.';
      debugPrint('MICHI_ADS initialization error');
      return _AdsPermissionResult.retryableFailure;
    }
  }

  Future<void> showPrivacyOptions() {
    if (_disposed || !enabled) return Future<void>.value();
    return _privacyOperation ??= _showPrivacyOptions().whenComplete(() {
      _privacyOperation = null;
    });
  }

  Future<void> _showPrivacyOptions() async {
    await initialize();
    if (_disposed || _consentUpdate != null || !privacyOptionsRequired) return;
    // Removing ready unmounts the banner before the privacy form appears.
    ready = false;
    busy = true;
    error = null;
    _notify();
    try {
      try {
        await _backend.showPrivacyOptionsForm();
      } catch (e) {
        if (_disposed) return;
        error = 'Ad privacy options could not be opened.';
        _logConsentError('privacy options', e);
      }
      if (_disposed) return;
      final result = await _resolvePermission();
      if (!_disposed) _recordStartupResult(result);
    } finally {
      if (!_disposed) {
        busy = false;
        _notify();
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _logConsentError(String phase, Object failure) {
    if (failure is FormError && kDebugMode) {
      final detail = failure.message.replaceAll(
        RegExp(r'[a-fA-F0-9]{32}'),
        '[redacted]',
      );
      debugPrint(
        'MICHI_ADS $phase error code=${failure.errorCode} message=$detail',
      );
    } else {
      debugPrint('MICHI_ADS $phase error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    ready = false;
    super.dispose();
  }
}
