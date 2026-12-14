import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:michi/core/ads/ads_controller.dart';
import 'package:michi/shared/home_banner_ad.dart';

class _AdsController extends AdsController {
  _AdsController({bool allowed = true}) {
    ready = allowed;
  }

  void permission(bool allowed) {
    ready = allowed;
    notifyListeners();
  }
}

class _LoadFailure extends LoadAdError {
  _LoadFailure([int code = 3])
    : super(code, 'test.domain', 'No inventory', null);
}

class _Banner implements HomeBannerHandle {
  _Banner({
    required this.id,
    required this.onLoaded,
    required this.onFailed,
    required this.onImpression,
    required this.request,
    required this.unit,
  });
  final int id;
  final VoidCallback onLoaded;
  final ValueChanged<LoadAdError> onFailed;
  final VoidCallback onImpression;
  final AdRequest request;
  final String unit;
  int loads = 0;
  int disposals = 0;

  @override
  Future<void> load() async => loads++;
  @override
  Future<void> dispose() async => disposals++;
  @override
  Widget buildWidget() => SizedBox(key: ValueKey('banner-$id'));
}

class _Factory implements HomeBannerFactory {
  final widths = <int>[];
  final banners = <_Banner>[];
  final pendingSizes = <Completer<AdSize?>>[];
  bool delaySizes = false;
  bool noSize = false;

  @override
  Future<AdSize?> adaptiveSize(int width) async {
    widths.add(width);
    if (delaySizes) {
      final pending = Completer<AdSize?>();
      pendingSizes.add(pending);
      return pending.future;
    }
    return noSize ? null : AdSize(width: width, height: 60);
  }

  @override
  HomeBannerHandle create({
    required String unitId,
    required AdSize size,
    required AdRequest request,
    required VoidCallback onLoaded,
    required ValueChanged<LoadAdError> onFailed,
    required VoidCallback onImpression,
  }) {
    final banner = _Banner(
      id: banners.length,
      onLoaded: onLoaded,
      onFailed: onFailed,
      onImpression: onImpression,
      request: request,
      unit: unitId,
    );
    banners.add(banner);
    return banner;
  }
}

Future<void> _mount(
  WidgetTester tester,
  AdsController ads,
  _Factory factory, {
  bool visible = true,
  double width = 360,
  Orientation orientation = Orientation.portrait,
  String label = 'Advertisement',
  List<Duration> retryDelays = const [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
  ],
  Duration loadTimeout = const Duration(seconds: 45),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: orientation == Orientation.portrait
              ? const Size(400, 800)
              : const Size(800, 400),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: width,
            child: HomeBannerAd(
              ads: ads,
              visible: visible,
              label: label,
              factory: factory,
              retryDelays: retryDelays,
              loadTimeout: loadTimeout,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });

  testWidgets(
    'transient banner failures recover with bounded backoff, not rebuild loops',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      const delays = [Duration(seconds: 1), Duration(seconds: 2)];
      await _mount(tester, ads, factory, retryDelays: delays);
      factory.banners.last.onFailed(_LoadFailure(2));
      await tester.pump();
      await _mount(tester, ads, factory, retryDelays: delays);
      expect(factory.banners, hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(factory.banners, hasLength(2));
      expect(factory.banners.first.disposals, 1);
      factory.banners.first.onLoaded();
      expect(find.text('Advertisement'), findsNothing);
      factory.banners.last.onFailed(_LoadFailure());
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(factory.banners, hasLength(3));
      factory.banners.last.onFailed(_LoadFailure(2));
      await tester.pump(const Duration(minutes: 5));
      expect(factory.banners, hasLength(3));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets(
    'invalid ad request stays blocked instead of retrying configuration errors',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(
        tester,
        ads,
        factory,
        retryDelays: const [Duration(seconds: 1)],
      );
      factory.banners.single.onFailed(_LoadFailure(1));
      await tester.pump(const Duration(minutes: 5));
      expect(factory.banners, hasLength(1));
      expect(find.text('Advertisement'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets(
    'a stalled load retries once and late callbacks cannot revive the old banner',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(
        tester,
        ads,
        factory,
        retryDelays: const [Duration(seconds: 1)],
        loadTimeout: const Duration(seconds: 2),
      );
      final old = factory.banners.single;
      await tester.pump(const Duration(seconds: 2));
      expect(old.disposals, 1);
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(factory.banners, hasLength(2));
      old.onLoaded();
      factory.banners.last.onLoaded();
      await tester.pump();
      expect(find.byKey(const ValueKey('banner-0')), findsNothing);
      expect(find.byKey(const ValueKey('banner-1')), findsOneWidget);
      await tester.pump(const Duration(minutes: 5));
      expect(factory.banners, hasLength(2));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets(
    'stalled adaptive sizing recovers and ignores the late old size',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory()..delaySizes = true;
      await _mount(
        tester,
        ads,
        factory,
        retryDelays: const [Duration(seconds: 1)],
        loadTimeout: const Duration(seconds: 2),
      );
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(factory.pendingSizes, hasLength(2));
      factory.pendingSizes.first.complete(const AdSize(width: 360, height: 60));
      await tester.pump();
      expect(factory.banners, isEmpty);
      factory.pendingSizes.last.complete(const AdSize(width: 360, height: 60));
      await tester.pump();
      expect(factory.banners, hasLength(1));
      factory.banners.single.onLoaded();
      await tester.pump();
      expect(find.text('Advertisement'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  for (final boundary in ['hidden', 'consent', 'background', 'dispose']) {
    testWidgets('pending banner retry is cancelled at $boundary boundary', (
      tester,
    ) async {
      final ads = _AdsController();
      final factory = _Factory();
      const delays = [Duration(seconds: 1)];
      await _mount(tester, ads, factory, retryDelays: delays);
      factory.banners.single.onFailed(_LoadFailure(2));
      await tester.pump();
      switch (boundary) {
        case 'hidden':
          await _mount(
            tester,
            ads,
            factory,
            visible: false,
            retryDelays: delays,
          );
        case 'consent':
          ads.permission(false);
        case 'background':
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.paused,
          );
        case 'dispose':
          await tester.pumpWidget(const SizedBox());
      }
      await tester.pump(const Duration(seconds: 5));
      expect(factory.banners, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    });
  }

  testWidgets(
    'missing consent or unsupported startup never contacts banner SDK',
    (tester) async {
      final ads = _AdsController(allowed: false);
      final factory = _Factory();
      await _mount(tester, ads, factory);
      expect(factory.widths, isEmpty);
      expect(factory.banners, isEmpty);
      expect(find.text('Advertisement'), findsNothing);

      ads.permission(true);
      await tester.pump();
      await tester.pump();
      expect(factory.banners, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets(
    'only loaded ads display with a sized view and translated label',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(tester, ads, factory, label: '広告');
      final banner = factory.banners.single;
      expect(banner.loads, 1);
      expect(banner.request.nonPersonalizedAds, isTrue);
      expect(banner.unit, AdMobConfig.sampleBanner);
      expect(find.text('広告'), findsNothing);

      banner.onLoaded();
      await tester.pump();
      expect(find.text('広告'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('banner-0'))),
        const Size(360, 60),
      );
      await tester.pumpWidget(const SizedBox());
      expect(banner.disposals, 1);
      ads.dispose();
    },
  );

  testWidgets('hidden or offline Home immediately disposes and cannot revive', (
    tester,
  ) async {
    final ads = _AdsController();
    final factory = _Factory();
    await _mount(tester, ads, factory);
    final first = factory.banners.single;
    first.onLoaded();
    await tester.pump();
    await _mount(tester, ads, factory, visible: false);
    expect(first.disposals, 1);
    expect(find.text('Advertisement'), findsNothing);
    first.onLoaded();
    first.onFailed(_LoadFailure());
    await tester.pump();
    expect(find.byKey(const ValueKey('banner-0')), findsNothing);
    expect(factory.banners, hasLength(1));

    await _mount(tester, ads, factory);
    expect(factory.banners, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    ads.dispose();
  });

  testWidgets('revoked permission removes an already displayed banner', (
    tester,
  ) async {
    final ads = _AdsController();
    final factory = _Factory();
    await _mount(tester, ads, factory);
    final banner = factory.banners.single;
    banner.onLoaded();
    await tester.pump();

    ads.permission(false);
    expect(banner.disposals, 1);
    await tester.pump();
    expect(find.text('Advertisement'), findsNothing);
    expect(factory.banners, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    ads.dispose();
  });

  testWidgets(
    'background pause disposes and resume requests one fresh banner',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(tester, ads, factory);
      final first = factory.banners.single;
      first.onLoaded();
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(first.disposals, 1);
      // Paused apps stop scheduling normal frames. Render the already-cleared
      // state explicitly so this assertion inspects the new widget tree.
      tester.binding.scheduleForcedFrame();
      await tester.pump();
      expect(find.text('Advertisement'), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      expect(factory.banners, hasLength(1));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(factory.banners, hasLength(2));
      await _mount(tester, ads, factory);
      expect(factory.banners, hasLength(2));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets('late adaptive result after route hides never creates an ad', (
    tester,
  ) async {
    final ads = _AdsController();
    final factory = _Factory()..delaySizes = true;
    await _mount(tester, ads, factory);
    expect(factory.pendingSizes, hasLength(1));
    await _mount(tester, ads, factory, visible: false);
    factory.pendingSizes.single.complete(const AdSize(width: 360, height: 60));
    await tester.pump();
    expect(factory.banners, isEmpty);
    expect(find.text('Advertisement'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    ads.dispose();
  });

  testWidgets(
    'late callback after removal is ignored without setState errors',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(tester, ads, factory);
      final banner = factory.banners.single;
      await tester.pumpWidget(const SizedBox());
      banner.onLoaded();
      banner.onImpression();
      banner.onFailed(_LoadFailure());
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(banner.disposals, 1);
      ads.dispose();
    },
  );

  testWidgets(
    'failure collapses placement and rebuilds do not retry inventory',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(tester, ads, factory);
      final banner = factory.banners.single;
      banner.onFailed(_LoadFailure());
      await tester.pump();
      expect(banner.disposals, 1);
      expect(find.text('Advertisement'), findsNothing);
      await _mount(tester, ads, factory);
      await _mount(tester, ads, factory);
      banner.onLoaded();
      await tester.pump();
      expect(find.text('Advertisement'), findsNothing);
      expect(factory.banners, hasLength(1));
      expect(factory.widths, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets(
    'width and orientation changes retire old ad without duplicates',
    (tester) async {
      final ads = _AdsController();
      final factory = _Factory();
      await _mount(tester, ads, factory);
      final first = factory.banners.single;
      first.onLoaded();
      await tester.pump();
      await _mount(tester, ads, factory);
      expect(factory.banners, hasLength(1));

      await _mount(tester, ads, factory, width: 300);
      expect(first.disposals, 1);
      expect(factory.widths, [360, 300]);
      expect(find.text('Advertisement'), findsNothing);
      first.onLoaded();
      await tester.pump();
      expect(find.text('Advertisement'), findsNothing);

      final second = factory.banners.last;
      await _mount(
        tester,
        ads,
        factory,
        width: 300,
        orientation: Orientation.landscape,
      );
      expect(second.disposals, 1);
      expect(factory.banners, hasLength(3));
      expect(factory.widths, [360, 300, 300]);
      await tester.pumpWidget(const SizedBox());
      ads.dispose();
    },
  );

  testWidgets('unavailable adaptive size stays collapsed without retry loop', (
    tester,
  ) async {
    final ads = _AdsController();
    final factory = _Factory()..noSize = true;
    await _mount(tester, ads, factory);
    await _mount(tester, ads, factory);
    expect(factory.widths, [360]);
    expect(factory.banners, isEmpty);
    expect(find.text('Advertisement'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    ads.dispose();
  });
}
