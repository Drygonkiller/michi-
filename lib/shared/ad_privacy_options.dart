import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ads/ads_controller.dart';
import '../core/app_controller.dart';
import 'localized_text.dart';
import 'widgets.dart';

/// UMP decides whether this entry point is required for the current user.
class AdPrivacyOptions extends ConsumerWidget {
  const AdPrivacyOptions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ads = ref.watch(adsProvider);
    if (!ads.privacyOptionsRequired) return const SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.privacy_tip_outlined),
      title: const LocalizedText('Ad privacy choices'),
      trailing: const Icon(Icons.chevron_right),
      enabled: !ads.busy,
      onTap: () async {
        await ads.showPrivacyOptions();
        if (context.mounted && ads.error != null) {
          showMessage(
            context,
            ref
                .read(appProvider)
                .t('Ad privacy choices are unavailable. Try again later.'),
          );
        }
      },
    );
  }
}
