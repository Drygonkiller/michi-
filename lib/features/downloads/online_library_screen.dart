import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_controller.dart';
import '../../core/study_repository.dart';
import '../../shared/widgets.dart';
import 'question_sets.dart';
import 'question_sets_screen.dart';

class OnlineLibraryScreen extends ConsumerStatefulWidget {
  const OnlineLibraryScreen({super.key});
  @override
  ConsumerState<OnlineLibraryScreen> createState() => _OnlineLibraryState();
}

class _OnlineLibraryState extends ConsumerState<OnlineLibraryScreen> {
  (StudyRepository, int, int, bool)? _content;
  Future<List<StudyTrackCount>>? _counts;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final content = (
      app.repo,
      app.onlineLibraryRevision,
      app.onlineQuestionCount,
      app.onlineUpdateDeferred,
    );
    if (_content != content) {
      _content = content;
      _counts = app.repo.studyTrackCounts();
    }
    return Scaffold(
      appBar: AppBar(title: Text(app.t('Question library'))),
      body: PageBody(
        children: [
          const SizedBox(height: 12),
          Text(
            app.t('More to learn.\nOne step at a time.'),
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 22),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${app.onlineQuestionCount}',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                Text(app.t('Original practice questions')),
                const SizedBox(height: 12),
                Text(
                  app.t(
                    'Questions and lessons come from the online library. Internet access is required to study.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: app.onlineLibraryLoading
                ? null
                : () async {
                    await app.retryOnlineAccess();
                    if (context.mounted && app.onlineReady) {
                      showMessage(
                        context,
                        app.onlineUpdateDeferred
                            ? 'Finish your saved session to receive the updated questions.'
                            : 'Question library updated.',
                      );
                    }
                  },
            icon: const Icon(Icons.refresh),
            label: Text(app.t('Refresh questions')),
          ),
          if (app.onlineUpdateDeferred)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                app.t(
                  'Finish your saved session to receive the updated questions.',
                ),
              ),
            ),
          SectionTitle('Your study tracks'),
          FutureBuilder<List<StudyTrackCount>>(
            future: _counts,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return EmptyState(
                  'Question library',
                  'Study tracks could not be loaded.',
                  action: 'Retry',
                  onAction: () => setState(() {
                    _counts = app.repo.studyTrackCounts();
                  }),
                );
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final counts = <String, int>{};
              final selection = <String, QuestionSetTrack>{};
              for (final question in snapshot.data!) {
                final label =
                    question.exam == 'jlpt' ||
                        (question.exam == 'jpt' && question.level.isNotEmpty)
                    ? '${examLabelLocal(question.exam)} ${question.level}'
                    : question.exam == 'ssw'
                    ? 'SSW · ${question.fieldId}'
                    : examLabelLocal(question.exam);
                counts[label] = (counts[label] ?? 0) + question.count;
                selection[label] = QuestionSetTrack(
                  exam: question.exam,
                  level: question.level,
                  fieldId: question.fieldId,
                );
              }
              final tracks = counts.keys.toList()..sort();
              return Column(
                children: [
                  for (final track in tracks)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.auto_stories_outlined),
                      title: Text(track),
                      subtitle: Text(app.t('Choose a question set')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('${counts[track]}'),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => QuestionSetsScreen(
                            track: selection[track]!,
                            title: track,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          Text(
            app.t(
              'Original practice material. Independent educator review is still required.',
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
