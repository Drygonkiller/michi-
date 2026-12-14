import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/ads/ads_controller.dart';

/// Keeps SDK objects behind a small boundary so lifecycle tests never request
/// ads or mount native views.
abstract interface class HomeBannerFactory {
  Future<AdSize?> adaptiveSize(int width);

  HomeBannerHandle create({
    required String unitId,
    required AdSize size,
    required AdRequest request,
    required VoidCallback onLoaded,
    required ValueChanged<LoadAdError> onFailed,
    required VoidCallback onImpression,
  });
}

abstract interface class HomeBannerHandle {
  Future<void> load();
  Future<void> dispose();
  Widget buildWidget();
}

class GoogleHomeBannerFactory implements HomeBannerFactory {
  const GoogleHomeBannerFactory();

  @override
  Future<AdSize?> adaptiveSize(int width) =>
      AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);

  @override
  HomeBannerHandle create({
    required String unitId,
    required AdSize size,
    required AdRequest request,
    required VoidCallback onLoaded,
    required ValueChanged<LoadAdError> onFailed,
    required VoidCallback onImpression,
  }) => _GoogleBannerHandle(
    BannerAd(
      adUnitId: unitId,
      size: size,
      request: request,
      listener: BannerAdListener(
        onAdLoaded: (_) => onLoaded(),
        onAdFailedToLoad: (_, error) => onFailed(error),
        onAdImpression: (_) => onImpression(),
      ),
    ),
  );
}

class _GoogleBannerHandle implements HomeBannerHandle {
  _GoogleBannerHandle(this.ad);
  final BannerAd ad;

  @override
  Future<void> load() => ad.load();
  @override
  Future<void> dispose() => ad.dispose();
  @override
  Widget buildWidget() => AdWidget(ad: ad);
}

typedef _BannerRequest = ({
  int width,
  Orientation orientation,
  String unit,
  bool testing,
});

/// A single, unobtrusive Home placement. Hidden/offline routes, missing consent,
/// and background apps never keep a banner or start a new request.
class HomeBannerAd extends StatefulWidget {
  const HomeBannerAd({
    super.key,
    required this.ads,
    required this.visible,
    this.label = 'Advertisement',
    this.factory = const GoogleHomeBannerFactory(),
    this.retryDelays = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 2),
    ],
    this.loadTimeout = const Duration(seconds: 45),
  });

  final AdsController ads;
  final bool visible;
  final String label;
  final HomeBannerFactory factory;
  final List<Duration> retryDelays;
  final Duration loadTimeout;

  @override
  State<HomeBannerAd> createState() => _HomeBannerAdState();
}

class _HomeBannerAdState extends State<HomeBannerAd>
    with WidgetsBindingObserver {
  HomeBannerHandle? _banner;
  AdSize? _size;
  _BannerRequest? _attempt;
  bool _loaded = false;
  bool _foreground = true;
  int _epoch = 0;
  int _retryCount = 0;
  Timer? _retryTimer, _loadTimer;

  bool get _active => _foreground && widget.visible && widget.ads.ready;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    widget.ads.addListener(_adsChanged);
  }

  @override
  void didUpdateWidget(HomeBannerAd oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ads != widget.ads) {
      oldWidget.ads.removeListener(_adsChanged);
      widget.ads.addListener(_adsChanged);
      _invalidate();
    }
    if (!_active || oldWidget.factory != widget.factory) _invalidate();
  }

  void _adsChanged() {
    if (!mounted) return;
    if (!_active) _invalidate();
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!_foreground) _invalidate();
    if (mounted) setState(() {});
  }

  void _disposeBanner(HomeBannerHandle? banner) {
    if (banner == null) return;
    unawaited(
      banner.dispose().catchError((Object _) {
        debugPrint('MICHI_ADS banner_dispose_failed');
      }),
    );
  }

  void _invalidate({bool clearAttempt = true, bool resetRetries = true}) {
    _epoch++;
    _retryTimer?.cancel();
    _loadTimer?.cancel();
    _retryTimer = null;
    _loadTimer = null;
    _disposeBanner(_banner);
    _banner = null;
    _size = null;
    _loaded = false;
    if (clearAttempt) _attempt = null;
    if (resetRetries) _retryCount = 0;
  }

  bool _current(int epoch, _BannerRequest request) =>
      mounted && _active && _epoch == epoch && _attempt == request;

  void _scheduleRequest(_BannerRequest request, {bool resetRetries = true}) {
    // Also remembers failed attempts: rebuilds cannot create a retry loop.
    _invalidate(resetRetries: resetRetries);
    _attempt = request;
    final epoch = _epoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current(epoch, request)) unawaited(_load(epoch, request));
    });
  }

  void _failed(int epoch, _BannerRequest request, {bool retryable = true}) {
    if (!_current(epoch, request)) return;
    setState(() {
      _invalidate(clearAttempt: false, resetRetries: false);
      if (!retryable || _retryCount >= widget.retryDelays.length) return;
      final delay = widget.retryDelays[_retryCount++];
      final retryEpoch = _epoch;
      _retryTimer = Timer(delay, () {
        _retryTimer = null;
        if (!_current(retryEpoch, request)) return;
        setState(() => _scheduleRequest(request, resetRetries: false));
      });
    });
  }

  Future<void> _load(int epoch, _BannerRequest request) async {
    try {
      final size = await widget.factory
          .adaptiveSize(request.width)
          .timeout(widget.loadTimeout);
      if (!_current(epoch, request)) return;
      if (size == null ||
          size.width <= 0 ||
          size.height <= 0 ||
          size.width > request.width) {
        debugPrint('MICHI_ADS banner_size_unavailable');
        _failed(epoch, request);
        return;
      }
      final banner = widget.factory.create(
        unitId: request.unit,
        size: size,
        request: const AdRequest(nonPersonalizedAds: true),
        onLoaded: () {
          if (!_current(epoch, request) || _banner == null) return;
          _loadTimer?.cancel();
          _loadTimer = null;
          debugPrint('MICHI_ADS banner_loaded unit=${request.unit}');
          setState(() => _loaded = true);
        },
        onFailed: (error) {
          if (!_current(epoch, request)) return;
          final message = error.message.replaceAll(RegExp(r'[\r\n]+'), ' ');
          debugPrint(
            'MICHI_ADS banner_failed unit=${request.unit} '
            'code=${error.code} domain=${error.domain} message=$message',
          );
          // Invalid-request errors need a configuration fix. Network/no-fill
          // failures get a small, throttled retry budget while Home is visible.
          _failed(epoch, request, retryable: error.code != 1);
        },
        onImpression: () {
          if (_current(epoch, request) && _loaded) {
            debugPrint('MICHI_ADS banner_impression unit=${request.unit}');
          }
        },
      );
      _banner = banner;
      _size = size;
      _loadTimer = Timer(widget.loadTimeout, () {
        if (!_current(epoch, request) || _loaded) return;
        debugPrint('MICHI_ADS banner_load_timeout');
        _failed(epoch, request);
      });
      debugPrint(
        'MICHI_ADS banner_request '
        'mode=${widget.ads.config.modeLabel} unit=${request.unit}',
      );
      await banner.load().timeout(widget.loadTimeout);
    } catch (_) {
      if (!_current(epoch, request)) return;
      if (_loaded) return;
      debugPrint('MICHI_ADS banner_failed unit=${request.unit} sdk_error');
      _failed(epoch, request);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return const SizedBox.shrink();
    final orientation = MediaQuery.orientationOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth.floor()
            : 0;
        if (width <= 0) {
          _invalidate();
          return const SizedBox.shrink();
        }
        final request = (
          width: width,
          orientation: orientation,
          unit: widget.ads.config.bannerUnitId,
          testing: widget.ads.testing,
        );
        if (_attempt != request) _scheduleRequest(request);
        final banner = _banner;
        final size = _size;
        if (!_loaded || banner == null || size == null) {
          return const SizedBox.shrink();
        }
        return ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 2),
                child: Text(
                  widget.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Center(
                child: SizedBox(
                  width: size.width.toDouble(),
                  height: size.height.toDouble(),
                  child: banner.buildWidget(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.ads.removeListener(_adsChanged);
    _invalidate();
    super.dispose();
  }
}
