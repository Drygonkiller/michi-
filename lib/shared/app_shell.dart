import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_controller.dart';
import '../core/ads/ads_controller.dart';
import 'home_banner_ad.dart';
import 'preparation_banner.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final ads = ref.watch(adsProvider);
    final bannerVisible =
        const ['/home', '/learn', '/practice'].contains(location) &&
        app.onlineReady &&
        (!app.useBundledQuestions || app.networkAvailable) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final destinations = [
      ('/home', Icons.home_outlined, Icons.home_rounded, 'Home'),
      if (!app.useBundledQuestions) ...[
        (
          '/learn',
          Icons.auto_stories_outlined,
          Icons.auto_stories_rounded,
          'Learn',
        ),
        (
          '/practice',
          Icons.edit_note_outlined,
          Icons.edit_note_rounded,
          'Practice',
        ),
        (
          '/progress',
          Icons.bar_chart_outlined,
          Icons.bar_chart_rounded,
          'Progress',
        ),
      ],
      ('/profile', Icons.person_outline, Icons.person_rounded, 'Profile'),
    ];
    final index = destinations.indexWhere((item) => location == item.$1);
    void openDestination(int i) => context.go(destinations[i].$1);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 1000;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Row(
              children: [
                if (wide)
                  Container(
                    width: 100,
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Column(
                      children: [
                        const SizedBox(height: 26),
                        const Text('道', style: TextStyle(fontSize: 30)),
                        const SizedBox(height: 28),
                        Expanded(
                          child: NavigationRail(
                            selectedIndex: index < 0 ? 0 : index,
                            onDestinationSelected: openDestination,
                            labelType: NavigationRailLabelType.all,
                            destinations: destinations
                                .map(
                                  (e) => NavigationRailDestination(
                                    icon: Icon(e.$2),
                                    selectedIcon: Icon(e.$3),
                                    label: Text(app.t(e.$4)),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: child),
                      HomeBannerAd(
                        ads: ads,
                        visible: bannerVisible,
                        label: app.t('Advertisement'),
                        factory: location == '/home'
                            ? const GoogleHomeBannerFactory()
                            : const CompactBannerFactory(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: index < 0 ? 0 : index,
                  onDestinationSelected: openDestination,
                  destinations: destinations
                      .map(
                        (e) => NavigationDestination(
                          icon: Icon(e.$2),
                          selectedIcon: Icon(e.$3),
                          label: app.t(e.$4),
                        ),
                      )
                      .toList(),
                ),
        );
      },
    );
  }
}
