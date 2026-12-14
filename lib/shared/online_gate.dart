import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/theme/app_theme.dart';

/// Covers every route, including deep links and already-open practice, while
/// preserving the current session for reconnection. Cached content grants no
/// offline access.
class OnlineGate extends StatelessWidget {
  const OnlineGate({super.key, required this.app, required this.child});
  final AppController app;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!app.requireInternet) return child;
    final blocked = !app.onlineReady;
    return Stack(
      children: [
        ExcludeSemantics(
          excluding: blocked,
          child: ExcludeFocus(
            excluding: blocked,
            child: AbsorbPointer(
              absorbing: blocked,
              child: TickerMode(enabled: !blocked, child: child),
            ),
          ),
        ),
        if (blocked)
          Positioned.fill(
            child: PopScope(
              canPop: false,
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'michi 道',
                              style: TextStyle(
                                fontFamily: 'MichiSans',
                                fontSize: 38,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2,
                              ),
                            ),
                            const SizedBox(height: 32),
                            Icon(
                              app.checkingInternet
                                  ? Icons.cloud_sync_outlined
                                  : Icons.wifi_off_rounded,
                              size: 54,
                              color: MichiColors.orange,
                            ),
                            const SizedBox(height: 24),
                            Text(
                              app.t(
                                app.checkingInternet
                                    ? 'Connecting to Michi…'
                                    : app.onlineLibraryFailed
                                    ? 'The online library is unavailable'
                                    : 'Internet connection required',
                              ),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              app.t(
                                app.checkingInternet
                                    ? 'Checking your connection and loading the online library.'
                                    : 'Connect to Wi-Fi or mobile data to use Michi. Your saved session will be here when you reconnect.',
                              ),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 28),
                            if (app.checkingInternet)
                              const CircularProgressIndicator()
                            else
                              FilledButton.icon(
                                onPressed: app.retryOnlineAccess,
                                icon: const Icon(Icons.refresh),
                                label: Text(app.t('Try again')),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
