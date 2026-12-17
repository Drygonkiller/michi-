import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/ads/ads_controller.dart';
import '../core/app_controller.dart';
import 'home_banner_ad.dart';

/// Reserves layout space below study controls instead of covering them.
class PreparationBanner extends ConsumerWidget {
  const PreparationBanner({
    super.key,
    this.factory = const CompactBannerFactory(),
  });

  final HomeBannerFactory factory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final ads = ref.watch(adsProvider);
    final visible =
        app.onboarded &&
        app.onlineReady &&
        app.networkAvailable &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (!visible || !ads.ready) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.only(top: 16),
        child: HomeBannerAd(
          ads: ads,
          visible: visible,
          label: '広告',
          factory: factory,
        ),
      ),
    );
  }
}

class CompactBannerFactory extends GoogleHomeBannerFactory {
  const CompactBannerFactory();

  @override
  Future<AdSize?> adaptiveSize(int width) async =>
      width >= AdSize.banner.width ? AdSize.banner : null;
}
