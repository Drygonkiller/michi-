import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/app_controller.dart';
import '../core/ads/ads_controller.dart';
import 'home_banner_ad.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, required this.location});
  final Widget child;
  final String location;
  static const paths = [
    '/home',
    '/learn',
    '/practice',
    '/progress',
    '/profile',
  ];
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final ads = ref.watch(adsProvider);
    final homeVisible =
        location == '/home' &&
        app.onlineReady &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    final index = paths.indexWhere((p) => location.startsWith(p));
    final destinations = [
      (Icons.home_outlined, Icons.home_rounded, 'Home'),
      (Icons.auto_stories_outlined, Icons.auto_stories_rounded, 'Learn'),
      (Icons.edit_note_outlined, Icons.edit_note_rounded, 'Practice'),
      (Icons.bar_chart_outlined, Icons.bar_chart_rounded, 'Progress'),
      (Icons.person_outline, Icons.person_rounded, 'Profile'),
    ];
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
                            onDestinationSelected: (i) => context.go(paths[i]),
                            labelType: NavigationRailLabelType.all,
                            destinations: destinations
                                .map(
                                  (e) => NavigationRailDestination(
                                    icon: Icon(e.$1),
                                    selectedIcon: Icon(e.$2),
                                    label: Text(app.t(e.$3)),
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
                        visible: homeVisible,
                        label: app.t('Advertisement'),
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
                  onDestinationSelected: (i) => context.go(paths[i]),
                  destinations: destinations
                      .map(
                        (e) => NavigationDestination(
                          icon: Icon(e.$1),
                          selectedIcon: Icon(e.$2),
                          label: app.t(e.$3),
                        ),
                      )
                      .toList(),
                ),
        );
      },
    );
  }
}
