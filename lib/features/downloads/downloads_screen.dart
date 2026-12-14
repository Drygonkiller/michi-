import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';

class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});
  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadState();
}

class _DownloadState extends ConsumerState<DownloadsScreen> {
  List<InstalledPackage> installed = [];
  List<PackageManifest> remote = [];
  String? error;
  bool loading = true;
  String? busyId;
  double progress = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    try {
      installed = await app.repo.installedPackages();
      if (app.gateway.configured) remote = await app.gateway.manifests();
    } catch (e) {
      error =
          'Cloud catalog unavailable. Your downloaded packs are still usable.';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> download(PackageManifest m) async {
    final app = ref.read(appProvider);
    if (await app.repo.loadSession() != null) {
      if (mounted) {
        showMessage(
          context,
          'Finish your saved session before updating or redownloading its content.',
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      busyId = m.id;
      progress = 0;
      error = null;
    });
    try {
      if (m.id == 'michi-starter') {
        await app.repo.restoreStarter();
      } else {
        await app.gateway.downloadPackage(
          m,
          onProgress: (p) {
            if (mounted) setState(() => progress = p);
          },
        );
      }
      await load();
      if (mounted) {
        showMessage(
          context,
          '${m.title} downloaded. Text is available offline; media stays available while cached.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Download paused. Tap to retry. $e');
    }
    if (mounted) setState(() => busyId = null);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: Text(app.t('Downloads'))),
      body: PageBody(
        children: [
          LocalizedText(
            'Good learning\ngoes everywhere.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          const LocalizedText(
            'Download once. Study whenever. Updated packs keep your progress and notes.',
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            SurfaceCard(
              child: Text(
                error!,
                style: const TextStyle(color: MichiColors.orange),
              ),
            ),
          ],
          if (loading)
            const Padding(
              padding: EdgeInsets.all(30),
              child: LinearProgressIndicator(),
            )
          else ...[
            SectionTitle('On this device'),
            if (installed.isEmpty)
              const EmptyState(
                'No installed packs',
                'Restore the included starter collection or download a cloud pack.',
              ),
            ...installed.map((p) {
              final m = p.manifest;
              final update = remote
                  .where((e) => e.id == m.id && e.version > m.version)
                  .firstOrNull;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.offline_pin_outlined,
                            color: MichiColors.green,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              m.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Pill('v${m.version}'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${m.questionCount} questions · ${(m.fileSize / 1024).toStringAsFixed(1)} KB compressed',
                        style: const TextStyle(fontSize: 12),
                      ),
                      Text(
                        'Downloaded ${p.downloadedAt.year}/${p.downloadedAt.month}/${p.downloadedAt.day}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: MichiColors.muted,
                        ),
                      ),
                      if (update != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Update available · v${update.version}',
                          style: const TextStyle(
                            color: MichiColors.orange,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                      if (busyId == m.id) ...[
                        const SizedBox(height: 14),
                        LinearProgressIndicator(
                          value: progress == 0 ? null : progress,
                        ),
                        Text('${(progress * 100).round()}%'),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        children: [
                          TextButton.icon(
                            onPressed: busyId != null
                                ? null
                                : () => download(update ?? m),
                            icon: Icon(
                              update != null ? Icons.update : Icons.refresh,
                              size: 18,
                            ),
                            label: Text(
                              update != null ? 'Update' : 'Redownload',
                            ),
                          ),
                          TextButton.icon(
                            onPressed: busyId != null
                                ? null
                                : () async {
                                    final active = await app.repo.loadSession();
                                    if (active != null) {
                                      if (context.mounted) {
                                        showMessage(
                                          context,
                                          'Finish your saved session before removing its content.',
                                        );
                                      }
                                      return;
                                    }
                                    if (context.mounted &&
                                        await confirm(
                                          context,
                                          'Remove this content pack?',
                                          'Questions will be removed from this device. Your history, bookmarks and notes are preserved.',
                                          action: 'Remove',
                                        )) {
                                      await app.repo.deletePack(m.id);
                                      await load();
                                    }
                                  },
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const LocalizedText('Remove'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            if (!installed.any((p) => p.manifest.id == 'michi-starter')) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busyId != null
                    ? null
                    : () async {
                        setState(() => busyId = 'michi-starter');
                        await app.repo.restoreStarter();
                        await load();
                        if (mounted) setState(() => busyId = null);
                      },
                icon: const Icon(Icons.download_outlined),
                label: const LocalizedText('Restore starter collection'),
              ),
            ],
            SectionTitle('Available content packs'),
            if (!app.gateway.configured)
              const SurfaceCard(
                child: LocalizedText(
                  'The included collection works offline. Connect your Firebase project to publish and download additional content packs.',
                ),
              )
            else if (remote.isEmpty)
              const SurfaceCard(
                child: LocalizedText(
                  'No published cloud packs yet. An approved administrator can publish them through the content manager.',
                ),
              )
            else
              ...remote
                  .where((m) => !installed.any((p) => p.manifest.id == m.id))
                  .map(
                    (m) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              m.title,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${m.questionCount} questions · v${m.version} · ${(m.fileSize / 1024 / 1024).toStringAsFixed(2)} MB',
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: busyId != null
                                  ? null
                                  : () => download(m),
                              icon: const Icon(Icons.download_outlined),
                              label: Text(
                                busyId == m.id
                                    ? 'Downloading ${(progress * 100).round()}%'
                                    : 'Download pack',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ],
          const SizedBox(height: 24),
          const LocalizedText(
            'Packages are checked against their SHA-256 checksum, validated, and imported in a single database transaction.',
            style: TextStyle(fontSize: 12, color: MichiColors.muted),
          ),
        ],
      ),
    );
  }
}
