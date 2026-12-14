import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/localized_text.dart';
import '../../shared/widgets.dart';
import 'session_screen.dart';
import 'mock_builder.dart';
import 'study_course_picker.dart';

final _changingPracticeCourse = Expando<bool>('Michi course selection');

Future<void> _selectPracticeCourse(
  BuildContext context,
  AppController app,
  StudyCourse course,
) async {
  if (_changingPracticeCourse[app] == true) return;
  _changingPracticeCourse[app] = true;
  try {
    await applyStudyCourse(app, course);
    final active = await app.repo.loadSession();
    final selected = await app.repo.loadSessionForTrack(
      exam: course.exam,
      level: course.level,
      fieldId: course.fieldId,
    );
    if (!context.mounted || (active == null && selected == null)) return;
    if (course.exam == 'jpt') {
      await app.repo.pauseActiveSession();
      if (context.mounted) context.push('/jpt');
    } else {
      await startStudy(
        context,
        app,
        exam: course.exam,
        level: course.level,
        fieldId: course.fieldId,
        resumeWithoutPrompt: true,
      );
    }
  } catch (_) {
    if (context.mounted) {
      showMessage(context, 'Could not change course. Please retry.');
    }
  } finally {
    _changingPracticeCourse[app] = null;
  }
}

class PracticeScreen extends ConsumerWidget {
  const PracticeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return PageBody(
      children: [
        const SizedBox(height: 14),
        Text(
          app.t('Make knowledge\nyour own.'),
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 12),
        LocalizedText(
          'Practice with purpose. Learn from every answer.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        SectionTitle('Your focus'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['jlpt', 'jpt', 'ssw', 'jft']
              .map(
                (e) => ChoiceChip(
                  label: Text(examLabel(e)),
                  selected: app.exam == e,
                  onSelected: (_) => _selectPracticeCourse(
                    context,
                    app,
                    StudyCourse(
                      exam: e,
                      level: e == 'jlpt' ? app.level : '',
                      fieldId: e == 'ssw' ? app.fieldId : '',
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        if (app.exam == 'jlpt') ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: ['N5', 'N4', 'N3', 'N2', 'N1']
                .map(
                  (l) => ChoiceChip(
                    label: Text(l),
                    selected: app.level == l,
                    onSelected: (_) => _selectPracticeCourse(
                      context,
                      app,
                      StudyCourse(exam: 'jlpt', level: l),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
        if (app.exam == 'ssw') ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            key: ValueKey(
              'ssw-${app.fieldId}-${app.items('sswFields').where((f) => f['enabled'] != false).map((f) => f['id']).join('|')}',
            ),
            initialValue:
                app
                    .items('sswFields')
                    .any((f) => f['id'] == app.fieldId && f['enabled'] != false)
                ? app.fieldId
                : null,
            decoration: InputDecoration(labelText: app.t('Industry')),
            items: app
                .items('sswFields')
                .where((e) => e['enabled'] != false)
                .map(
                  (f) => DropdownMenuItem(
                    value: f['id'] as String,
                    child: Text(app.t('${f['title']}')),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) {
                _selectPracticeCourse(
                  context,
                  app,
                  StudyCourse(exam: 'ssw', fieldId: v),
                );
              }
            },
          ),
        ],
        if (app.exam == 'jpt') ...[
          const SizedBox(height: 18),
          SurfaceCard(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xff303d2b)
                : MichiColors.lime,
            onTap: () => context.push('/jpt'),
            child: Row(
              children: [
                const Icon(Icons.school_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.t('JPT levels'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(app.t('N1–N5 · images, audio and marks')),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward),
              ],
            ),
          ),
        ],
        SectionTitle('A quick step forward'),
        Row(
          children: [5, 10, 20, 50]
              .map(
                (n) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: n == 50 ? 0 : 8),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      onPressed: () => startStudy(context, app, count: n),
                      child: Column(
                        children: [
                          Text(
                            '$n',
                            style: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const LocalizedText(
                            'questions',
                            style: TextStyle(fontSize: 9),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 18),
        FutureBuilder<Map<String, dynamic>?>(
          future: app.repo.loadSession(),
          builder: (context, s) => s.data == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: SurfaceCard(
                    onTap: () => context.push('/session'),
                    child: const Row(
                      children: [
                        Icon(Icons.play_circle_outline),
                        SizedBox(width: 14),
                        Expanded(
                          child: LocalizedText('Continue your saved session'),
                        ),
                        Icon(Icons.arrow_forward),
                      ],
                    ),
                  ),
                ),
        ),
        SurfaceCard(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xff303d2b)
              : MichiColors.lime,
          onTap: () => startStudy(context, app, mode: 'daily', count: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Pill('DAILY CHALLENGE', icon: Icons.wb_sunny_outlined),
              const SizedBox(height: 16),
              LocalizedText(
                'A fresh mix for\nyour growing mind.',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),
              const LocalizedText(
                'Due reviews, recent mistakes, and new questions.',
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  LocalizedText(
                    'Start your challenge',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Spacer(),
                  Icon(Icons.arrow_forward),
                ],
              ),
            ],
          ),
        ),
        SectionTitle('Practice your way'),
        ...[
          (
            'Timed practice & mock exams',
            'Build confidence under exam conditions',
            Icons.timer_outlined,
            () => context.push('/mock-setup'),
          ),
          (
            'Mistake notebook',
            'Understand it. Try it. Remember it.',
            Icons.history_edu_outlined,
            () => context.push('/collection/mistakes'),
          ),
          (
            'Bookmarks',
            'Your saved questions, in one place',
            Icons.bookmark_outline,
            () => context.push('/collection/bookmarks'),
          ),
          (
            'Spaced review',
            'Revisit what is ready to be remembered',
            Icons.update,
            () => startStudy(context, app, mode: 'due', count: 20),
          ),
          (
            'Flashcards',
            'Recall vocabulary and kanji',
            Icons.style_outlined,
            () => context.push('/flashcards'),
          ),
        ].map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SurfaceCard(
              onTap: e.$4,
              child: Row(
                children: [
                  Icon(e.$3, color: MichiColors.orange),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocalizedText(
                          e.$1,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 5),
                        LocalizedText(
                          e.$2,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 20),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class MockSetupScreen extends ConsumerStatefulWidget {
  const MockSetupScreen({super.key});
  @override
  ConsumerState<MockSetupScreen> createState() => _SetupState();
}

class _SetupState extends ConsumerState<MockSetupScreen> {
  int count = 10, minutes = 15, difficulty = 0;
  String category = 'All';
  Map<String, dynamic>? config;
  MockBuild? mock;
  int available = 0;
  bool loading = true;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    final local = app
        .items('examConfigs')
        .where(
          (e) =>
              e['id'] ==
              '${app.exam}${app.exam == 'jlpt' ? '-${app.level.toLowerCase()}' : ''}',
        )
        .firstOrNull;
    config = local;
    if (!app.requireInternet && app.gateway.configured) {
      try {
        final remote = await app.gateway.remoteExamConfig(
          '${app.exam}${app.exam == 'jlpt' ? '-${app.level.toLowerCase()}' : ''}',
        );
        if (!mounted) return;
        if (remote.isNotEmpty) config = remote;
      } catch (_) {}
    }
    if (!mounted) return;
    final questions = await app.repo.questions(
      exam: app.exam,
      level: app.exam == 'jlpt' ? app.level : null,
      fieldId: app.exam == 'ssw' ? app.fieldId : null,
      limit: 500,
    );
    if (!mounted) return;
    available = questions.length;
    mock = await buildMock(
      app.repo,
      exam: app.exam,
      level: app.level,
      fieldId: app.fieldId,
      config: config ?? {},
    );
    if (!mounted) return;
    setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: const LocalizedText('Timed practice')),
      body: PageBody(
        children: [
          Pill(app.target),
          const SizedBox(height: 20),
          LocalizedText(
            'Meet the timer\nwith confidence.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          const LocalizedText(
            'Choose a focused session. Explanations stay hidden until you submit.',
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.all(20),
              child: LinearProgressIndicator(),
            )
          else ...[
            SectionTitle('Shape your session'),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: InputDecoration(labelText: app.t('Category')),
              items:
                  [
                        'All',
                        'Vocabulary',
                        'Kanji',
                        'Grammar',
                        'Reading',
                        'Listening',
                        'Safety',
                      ]
                      .map(
                        (c) =>
                            DropdownMenuItem(value: c, child: LocalizedText(c)),
                      )
                      .toList(),
              onChanged: (v) => setState(() => category = v!),
            ),
            const SizedBox(height: 16),
            const LocalizedText('Questions'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [5, 10, 20, 50]
                  .map(
                    (n) => ChoiceChip(
                      label: Text('$n'),
                      selected: count == n,
                      onSelected: (_) => setState(() => count = n),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 20),
            Text('$minutes ${app.t('minutes')}'),
            Slider(
              value: minutes.toDouble(),
              min: 5,
              max: 90,
              divisions: 17,
              label: '$minutes ${app.t('min')}',
              onChanged: (v) => setState(() => minutes = v.round()),
            ),
            SurfaceCard(
              child: Text(
                app.tf(
                  '{count} questions installed for your selected target. Sessions use up to the requested number of available questions.',
                  {'count': available},
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: available == 0
                  ? null
                  : () => startStudy(
                      context,
                      app,
                      mode: 'timed',
                      count: count,
                      category: category == 'All' ? null : category,
                      minutes: minutes,
                    ),
              icon: const Icon(Icons.timer_outlined),
              label: const LocalizedText('Start timed practice'),
            ),
            SectionTitle('Full mock readiness'),
            if (mock?.ready == true)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: FilledButton.icon(
                  onPressed: () => startStudy(
                    context,
                    app,
                    mode: 'mock',
                    ids: mock!.questionIds,
                    count: mock!.questionIds.length,
                    sections: mock!.sections,
                  ),
                  icon: const Icon(Icons.assignment_outlined),
                  label: Text(
                    app.tf('Start full mock · {count} questions', {
                      'count': mock!.questionIds.length,
                    }),
                  ),
                ),
              ),
            if (mock != null && !mock!.ready)
              ...mock!.issues.map(
                (issue) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: LocalizedText(
                    issue,
                    style: const TextStyle(
                      fontSize: 12,
                      color: MichiColors.orange,
                    ),
                  ),
                ),
              ),
            SurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${app.target} ${app.t('exam structure')}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 14),
                  ...((config?['sections'] as List?) ?? []).map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        '${app.t('${s['title'] ?? s['name'] ?? s['id']}')} · ${s['minutes'] ?? s['durationMinutes']} ${app.t('minutes')}',
                      ),
                    ),
                  ),
                  const LocalizedText(
                    'A full mock requires a complete, reviewed question bank and recorded listening material. The starter collection supports focused timed practice.',
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => context.push('/downloads'),
                    icon: const Icon(Icons.download_outlined),
                    label: const LocalizedText('View content packs'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key, required this.kind});
  final String kind;
  @override
  ConsumerState<CollectionScreen> createState() => _CollectionState();
}

class _CollectionState extends ConsumerState<CollectionScreen> {
  List<StudyQuestion> items = [];
  bool loading = true;
  String filter = 'All';
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    items = await app.repo.questions(
      mistakesOnly: widget.kind == 'mistakes',
      bookmarksOnly: widget.kind == 'bookmarks',
      category: filter == 'All' ? null : filter,
      limit: 200,
    );
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(
        title: LocalizedText(
          widget.kind == 'mistakes' ? 'Mistake notebook' : 'Bookmarks',
        ),
      ),
      body: PageBody(
        children: [
          LocalizedText(
            widget.kind == 'mistakes'
                ? 'Your next breakthrough\nstarts with a mistake.'
                : 'Keep the good\nthings close.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 8,
            children:
                [
                      'All',
                      'Vocabulary',
                      'Kanji',
                      'Grammar',
                      'Reading',
                      'Listening',
                    ]
                    .map(
                      (c) => ChoiceChip(
                        label: LocalizedText(c),
                        selected: filter == c,
                        onSelected: (_) {
                          setState(() => filter = c);
                          load();
                        },
                      ),
                    )
                    .toList(),
          ),
          const SizedBox(height: 20),
          if (loading)
            const LinearProgressIndicator()
          else if (items.isEmpty)
            EmptyState(
              widget.kind == 'mistakes'
                  ? 'A clean slate'
                  : 'Your collection is waiting',
              widget.kind == 'mistakes'
                  ? 'Questions you miss will appear here after you submit a practice session.'
                  : 'Tap the bookmark icon on any question to save it for later.',
              icon: widget.kind == 'mistakes'
                  ? Icons.history_edu_outlined
                  : Icons.bookmark_border,
            )
          else ...[
            FilledButton.icon(
              onPressed: () => startStudy(
                context,
                app,
                ids: items.map((q) => q.id).toList(),
                count: items.length,
                selectionKey: 'collection:${widget.kind}',
              ),
              icon: const Icon(Icons.replay),
              label: Text(
                app.tf('Review {count} questions', {'count': items.length}),
              ),
            ),
            const SizedBox(height: 20),
            ...items.map(
              (q) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  onTap: () => startStudy(
                    context,
                    app,
                    ids: [q.id],
                    count: 1,
                    exam: q.exam,
                    level: q.level,
                    fieldId: q.fieldId,
                    selectionKey: 'question:${q.id}',
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        q.prompt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${examLabel(q.exam)} ${q.level} · ${app.t(q.category)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: MichiColors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class FlashcardScreen extends ConsumerStatefulWidget {
  const FlashcardScreen({super.key, this.category = 'Vocabulary'});
  final String category;
  @override
  ConsumerState<FlashcardScreen> createState() => _FlashState();
}

class _FlashState extends ConsumerState<FlashcardScreen> {
  List<StudyQuestion> cards = [];
  int index = 0;
  bool reveal = false, loading = true, grading = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final app = ref.read(appProvider);
    cards = await app.repo.questions(
      exam: app.exam,
      level: app.exam == 'jlpt' ? app.level : null,
      category: widget.category,
      limit: 50,
    );
    if (mounted) setState(() => loading = false);
  }

  Future<void> grade(int quality) async {
    if (grading || !reveal || index >= cards.length) return;
    setState(() => grading = true);
    try {
      await ref.read(appProvider).repo.gradeReview(cards[index].id, quality);
      if (mounted) {
        setState(() {
          index++;
          reveal = false;
          grading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => grading = false);
        showMessage(context, 'Could not save your review. Please try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text('${app.t(widget.category)} ${app.t('flashcards')}'),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : cards.isEmpty
          ? const EmptyState(
              'No cards available',
              'Choose a level with downloaded vocabulary or kanji questions.',
            )
          : index >= cards.length
          ? EmptyState(
              'A little more, remembered.',
              'Your review schedule is saved. Come back when these cards are due.',
              action: 'Done',
              onAction: () => context.pop(),
            )
          : PageBody(
              children: [
                Row(
                  children: [
                    Pill(app.target),
                    const Spacer(),
                    Text('${index + 1} / ${cards.length}'),
                  ],
                ),
                const SizedBox(height: 24),
                SurfaceCard(
                  onTap: grading
                      ? null
                      : () => setState(() => reveal = !reveal),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 48,
                  ),
                  child: Column(
                    children: [
                      LocalizedText(
                        reveal ? 'RECALL & REFLECT' : 'READ & RECALL',
                        style: const TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.5,
                          color: MichiColors.orange,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        cards[index].prompt,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.8,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 24),
                      if (reveal) ...[
                        const Divider(),
                        const SizedBox(height: 24),
                        Text(
                          cards[index].correctAnswers
                              .map(
                                (id) =>
                                    cards[index].options
                                        .where((o) => o.id == id)
                                        .firstOrNull
                                        ?.text ??
                                    id,
                              )
                              .join(' · '),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          cards[index].explanations[app.explanationLanguage] ??
                              cards[index].explanations['en'] ??
                              '',
                          textAlign: TextAlign.center,
                        ),
                      ] else
                        const LocalizedText(
                          'Think of the answer. Tap to turn the card.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: MichiColors.muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (!reveal)
                  FilledButton(
                    onPressed: () => setState(() => reveal = true),
                    child: const LocalizedText('Reveal answer'),
                  )
                else ...[
                  const LocalizedText(
                    'How well did you recall it?',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: grading ? null : () => grade(1),
                          child: const LocalizedText('Difficult'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: grading ? null : () => grade(3),
                          child: const LocalizedText('Learning'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: grading ? null : () => grade(5),
                          child: const LocalizedText('Know it'),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                const LocalizedText(
                  'Spaced repetition adjusts your next review from your recall rating.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: MichiColors.muted),
                ),
              ],
            ),
    );
  }
}
