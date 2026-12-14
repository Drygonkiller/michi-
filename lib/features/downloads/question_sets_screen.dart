import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_controller.dart';
import '../../shared/widgets.dart';
import '../practice/session_screen.dart';
import '../practice/study_course_picker.dart';
import 'question_sets.dart';

class QuestionSetsScreen extends ConsumerStatefulWidget {
  const QuestionSetsScreen({
    super.key,
    required this.track,
    required this.title,
  });

  final QuestionSetTrack track;
  final String title;

  @override
  ConsumerState<QuestionSetsScreen> createState() => _QuestionSetsState();
}

class _QuestionSetsState extends ConsumerState<QuestionSetsScreen> {
  late final QuestionSetLibrary _library;
  late Future<List<QuestionSet>> _sets;
  int? _busy;
  String? _error;
  int _revision = -1;

  @override
  void initState() {
    super.initState();
    final app = ref.read(appProvider);
    _library = QuestionSetLibrary(
      repository: app.repo,
      preferences: app.prefs,
      requireOnline: app.requireOnlineAccess,
      loadMedia: (path) async {
        await app.media(path);
      },
    );
    _revision = app.onlineLibraryRevision;
    _sets = _library.load(widget.track);
  }

  void _reload() {
    setState(() {
      _error = null;
      _sets = _library.load(widget.track);
    });
  }

  Future<void> _download(QuestionSet set) async {
    if (_busy != null) return;
    setState(() {
      _busy = set.number;
      _error = null;
    });
    try {
      await _library.download(set);
      if (!mounted) return;
      showMessage(
        context,
        'Question set downloaded. Internet is still required to study.',
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not download this set. Check your internet connection, then retry or refresh the sets.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    if (_revision != app.onlineLibraryRevision && _busy == null) {
      _revision = app.onlineLibraryRevision;
      _sets = _library.load(widget.track);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: app.t('Refresh questions'),
            onPressed: _busy == null ? _reload : null,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<QuestionSet>>(
        future: _sets,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return EmptyState(
              'Question sets unavailable',
              'Your question sets could not be loaded. Please try again.',
              action: 'Retry',
              onAction: _reload,
            );
          }
          final sets = snapshot.data ?? [];
          if (sets.isEmpty) {
            return const EmptyState(
              'More questions are on the way',
              'Choose another study track while new questions are prepared.',
            );
          }
          return PageBody(
            children: [
              const SizedBox(height: 12),
              Text(
                app.t('Choose a question set'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 10),
              Text(
                app.t(
                  'Each set has different questions. Download a set, then start studying. Internet access is required.',
                ),
              ),
              const SizedBox(height: 20),
              if (_error != null) ...[
                Text(
                  app.t(_error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                const SizedBox(height: 16),
              ],
              for (final set in sets) _card(context, app, set),
            ],
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, AppController app, QuestionSet set) {
    final ready = _library.isDownloaded(set);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    app.tf('Question set {number}', {'number': set.number}),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (ready) const Icon(Icons.download_done, size: 20),
              ],
            ),
            const SizedBox(height: 7),
            Text(app.tf('{count} questions', {'count': set.questions.length})),
            const SizedBox(height: 12),
            if (_busy == set.number) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(app.t('Downloading…')),
            ] else
              Wrap(
                spacing: 10,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy == null ? () => _download(set) : null,
                    icon: Icon(ready ? Icons.refresh : Icons.download_outlined),
                    label: Text(app.t(ready ? 'Redownload' : 'Download set')),
                  ),
                  FilledButton.icon(
                    onPressed: !ready || _busy != null
                        ? null
                        : () async {
                            await applyStudyCourse(
                              app,
                              StudyCourse(
                                exam: widget.track.exam,
                                level: widget.track.level,
                                fieldId: widget.track.fieldId,
                              ),
                            );
                            if (!context.mounted) return;
                            await startStudy(
                              context,
                              app,
                              exam: widget.track.exam,
                              level: widget.track.level,
                              fieldId: widget.track.fieldId,
                              ids: set.questionIds,
                              count: set.questions.length,
                              selectionKey: set.storageKey,
                              resumeWithoutPrompt: true,
                            );
                          },
                    icon: const Icon(Icons.play_arrow),
                    label: Text(app.t('Start set')),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
