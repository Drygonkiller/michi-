import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:michi/core/ads/ads_controller.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/shared/home_banner_ad.dart';
import 'package:michi/shared/preparation_banner.dart';

import 'support/guest_test_support.dart';

class _Banner implements HomeBannerHandle {
  _Banner(this.loaded);
  final VoidCallback loaded;
  bool disposed = false;
  @override
  Future<void> load() async => scheduleMicrotask(loaded);
  @override
  Future<void> dispose() async {
    disposed = true;
  }

  @override
  Widget buildWidget() => const ColoredBox(
    key: ValueKey('test-preparation-ad'),
    color: Colors.green,
  );
}

class _Factory extends CompactBannerFactory {
  final banners = <_Banner>[];
  @override
  HomeBannerHandle create({
    required String unitId,
    required AdSize size,
    required AdRequest request,
    required VoidCallback onLoaded,
    required ValueChanged<LoadAdError> onFailed,
    required VoidCallback onImpression,
  }) {
    final banner = _Banner(onLoaded);
    banners.add(banner);
    return banner;
  }
}

void main() {
  test(
    'preparation banners are compact and collapse on narrow displays',
    () async {
      const factory = CompactBannerFactory();
      expect(await factory.adaptiveSize(384), AdSize.banner);
      expect(await factory.adaptiveSize(280), isNull);
    },
  );

  testWidgets(
    'ad is below controls, responds to consent, and hides for keyboard',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      final ads = AdsController()..ready = true;
      final factory = _Factory();
      var keyboard = 0.0;
      var answers = 0;
      late StateSetter change;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appProvider.overrideWith((ref) => fixture.app),
            adsProvider.overrideWith((ref) => ads),
          ],
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                change = setState;
                return MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
                  child: Scaffold(
                    body: Center(child: Text('Answers $answers')),
                    bottomNavigationBar: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FilledButton(
                          onPressed: () => setState(() => answers++),
                          child: const Text('Next'),
                        ),
                        PreparationBanner(factory: factory),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final banner = find.byKey(const ValueKey('test-preparation-ad'));
      expect(banner, findsOneWidget);
      expect(
        tester.getTopLeft(banner).dy -
            tester.getBottomLeft(find.byType(FilledButton)).dy,
        greaterThanOrEqualTo(16),
      );
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Answers 1'), findsOneWidget);
      change(() => keyboard = 200);
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(factory.banners.first.disposed, isTrue);
      change(() => keyboard = 0);
      await tester.pumpAndSettle();
      expect(banner, findsOneWidget);
      ads.ready = false;
      ads.notifyListeners();
      await tester.pumpAndSettle();
      expect(banner, findsNothing);
      expect(factory.banners.last.disposed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
