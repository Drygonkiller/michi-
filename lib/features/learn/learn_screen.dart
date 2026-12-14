import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';
import '../practice/session_screen.dart';

class LearnScreen extends ConsumerStatefulWidget {
  const LearnScreen({super.key});
  @override
  ConsumerState<LearnScreen> createState() => _LearnState();
}

class _LearnState extends ConsumerState<LearnScreen> {
  String tab = 'Lessons';
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final lessons = app
        .items('lessons')
        .where(
          (e) =>
              e['exam'] == app.exam &&
              (app.exam != 'jlpt' || e['level'] == app.level),
        )
        .toList();
    final words = app
        .items(tab == 'Kanji' ? 'kanji' : 'vocabulary')
        .where((e) => app.exam != 'jlpt' || e['level'] == app.level)
        .toList();
    return PageBody(
      children: [
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                app.t('A little wiser,\nevery day.'),
                style: Theme.of(context).textTheme.headlineLarge,
              ),
            ),
            IconButton(
              tooltip: app.t('Search'),
              onPressed: () => context.push('/search'),
              icon: const Icon(Icons.search),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LocalizedText(
          'Build understanding before you test it.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ['jlpt', 'jpt', 'ssw', 'jft']
              .map(
                (e) => ChoiceChip(
                  label: Text(examLabel(e)),
                  selected: app.exam == e,
                  onSelected: (_) => app.set('exam', e),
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
                    onSelected: (_) => app.set('level', l),
                  ),
                )
                .toList(),
          ),
        ],
        const SizedBox(height: 24),
        SegmentedButton<String>(
          segments: [
            'Lessons',
            'Vocabulary',
            'Kanji',
          ].map((e) => ButtonSegment(value: e, label: Text(app.t(e)))).toList(),
          selected: {tab},
          onSelectionChanged: (v) => setState(() => tab = v.first),
        ),
        if (tab == 'Lessons') ...[
          SectionTitle('${app.target} · ${lessons.length} ${app.t('lessons')}'),
          ...lessons.map(
            (l) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                onTap: () => context.push('/lesson/${l['id']}'),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        categoryIcon(l['category'] as String? ?? 'Grammar'),
                        color: MichiColors.green,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l['title'] as String,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            l['subtitle'] as String? ?? '',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${app.t('${l['category']}')}  ·  ${l['minutes']} ${app.t('min')}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: MichiColors.orange,
                            ),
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
          if (lessons.isEmpty)
            EmptyState(
              'More lessons are on the way',
              'Practice the downloaded question collection while new packs are prepared.',
              action: 'Practice',
              onAction: () => context.go('/practice'),
            ),
        ] else ...[
          SectionTitle(
            tab == 'Kanji' ? 'Characters to know' : 'Words to know',
            action: 'Flashcards',
            onAction: () => context.push('/flashcards?category=$tab'),
          ),
          ...words.map(
            (w) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('${w['word'] ?? w['character']}'),
                    content: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${w['kana'] ?? '${w['onyomi']} · ${w['kunyomi']}'}',
                          ),
                          const SizedBox(height: 12),
                          Text('${w['meaning']}'),
                          const SizedBox(height: 16),
                          Text(
                            '${w['example'] ?? ''}',
                            style: const TextStyle(fontSize: 20),
                          ),
                          const SizedBox(height: 8),
                          Text('${w['translation'] ?? w['compounds'] ?? ''}'),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const LocalizedText('Close'),
                      ),
                      FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                          startStudy(
                            this.context,
                            app,
                            category: tab,
                            count: 5,
                          );
                        },
                        child: const LocalizedText('Practice'),
                      ),
                    ],
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: tab == 'Kanji' ? 50 : 100,
                      child: Text(
                        '${w['word'] ?? w['character']}',
                        style: TextStyle(
                          fontSize: tab == 'Kanji' ? 32 : 21,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${w['kana'] ?? '${w['onyomi']} · ${w['kunyomi']}'}',
                            style: const TextStyle(fontSize: 12),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${w['meaning']}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ],
                      ),
                    ),
                    Pill('${w['level']}'),
                  ],
                ),
              ),
            ),
          ),
          if (words.isEmpty)
            const EmptyState(
              'No cards in this selection',
              'Choose a JLPT level to browse the starter vocabulary and kanji.',
            ),
        ],
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: () => context.push('/downloads'),
          icon: const Icon(Icons.download_outlined),
          label: Text(app.t('Manage downloads')),
        ),
      ],
    );
  }
}

class LessonScreen extends ConsumerStatefulWidget {
  const LessonScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<LessonScreen> createState() => _LessonState();
}

class _LessonState extends ConsumerState<LessonScreen> {
  final note = TextEditingController();
  bool saved = false;
  @override
  void initState() {
    super.initState();
    ref.read(appProvider).repo.note(widget.id).then((v) {
      if (mounted) note.text = v;
    });
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final found = app
        .items('lessons')
        .where((e) => e['id'] == widget.id)
        .toList();
    if (found.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'Lesson unavailable',
          'Choose a lesson from your downloaded collection.',
        ),
      );
    }
    final l = found.first;
    return Scaffold(
      appBar: AppBar(title: LocalizedText('${l['category']}')),
      body: PageBody(
        children: [
          Wrap(
            spacing: 8,
            children: [
              Pill('${examLabel(l['exam'] as String)} ${l['level'] ?? ''}'),
              Pill('${l['minutes']} ${app.t('min')}', icon: Icons.schedule),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '${l['title']}',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          Text(
            '${l['subtitle'] ?? ''}',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          SectionTitle('Understand'),
          SurfaceCard(
            child: Text(
              '${l['body']}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          SectionTitle('See it in context'),
          ...(l['examples'] as List? ?? []).map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e['japanese']}',
                      style: const TextStyle(fontSize: 23, height: 1.7),
                    ),
                    if (app.translations) ...[
                      const SizedBox(height: 12),
                      Text('${e['translation']}'),
                    ],
                  ],
                ),
              ),
            ),
          ),
          SectionTitle('Your notes'),
          TextField(
            controller: note,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: app.t('Make this lesson your own…'),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                await app.repo.saveNote(widget.id, note.text);
                if (mounted) setState(() => saved = true);
              },
              icon: Icon(saved ? Icons.check : Icons.save_outlined),
              label: LocalizedText(
                saved ? 'Saved on this device' : 'Save note',
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => startStudy(
              context,
              app,
              exam: l['exam'] as String,
              level: l['level'] as String? ?? '',
              category: l['category'] as String,
              ids: (l['questionIds'] as List? ?? []).cast<String>(),
              count: 5,
            ),
            icon: const Icon(Icons.arrow_forward),
            label: const LocalizedText('Try a mini test'),
          ),
        ],
      ),
    );
  }
}

class ExamScreen extends ConsumerWidget {
  const ExamScreen({super.key, required this.exam, this.fieldId});
  final String exam;
  final String? fieldId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final fields = app
        .items('sswFields')
        .where((e) => e['enabled'] != false)
        .toList();
    final field = fields.where((e) => e['id'] == fieldId).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(examLabel(exam))),
      body: PageBody(
        children: [
          Text(
            field == null
                ? app.tf('Find your way\nwith {exam}.', {
                    'exam': examLabel(exam),
                  })
                : app.t('${field['title']}'),
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          Text(
            field == null
                ? app.t(
                    'Original practice, clear explanations, and a plan that works for you.',
                  )
                : '${field['overview']}',
          ),
          if (exam == 'jlpt') ...[
            SectionTitle('Choose a level'),
            Wrap(
              spacing: 10,
              children: ['N5', 'N4', 'N3', 'N2', 'N1']
                  .map(
                    (l) => ChoiceChip(
                      label: Text(l),
                      selected: app.level == l,
                      onSelected: (_) => app.set('level', l),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (exam == 'ssw' && fieldId == null) ...[
            SectionTitle('Find your industry'),
            ...fields.map(
              (f) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  onTap: () async {
                    await app.set('fieldId', f['id'] as String);
                    if (context.mounted) context.push('/exam/ssw/${f['id']}');
                  },
                  child: Row(
                    children: [
                      const Icon(Icons.work_outline),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LocalizedText(
                              '${f['title']}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              '${f['subtitle'] ?? ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            SectionTitle('Build your skills'),
            ...[
              'Vocabulary',
              'Kanji',
              'Grammar',
              'Reading',
              'Listening',
              if (exam == 'ssw') 'Safety',
            ].map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  onTap: () => startStudy(
                    context,
                    app,
                    exam: exam,
                    fieldId: fieldId,
                    category: c,
                    count: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(categoryIcon(c), color: MichiColors.orange),
                      const SizedBox(width: 14),
                      Expanded(
                        child: LocalizedText(
                          c,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const Icon(Icons.arrow_forward, size: 19),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () async {
                await app.set('exam', exam);
                if (context.mounted) context.push('/mock-setup');
              },
              icon: const Icon(Icons.timer_outlined),
              label: const LocalizedText('Timed practice & mock setup'),
            ),
          ],
          SectionTitle('Stay informed'),
          SurfaceCard(
            onTap: () => context.push('/sources?exam=$exam'),
            child: const Row(
              children: [
                Icon(Icons.verified_outlined),
                SizedBox(width: 12),
                Expanded(
                  child: LocalizedText('Official information & sources'),
                ),
                Icon(Icons.open_in_new, size: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchState();
}

class _SearchState extends ConsumerState<SearchScreen> {
  List<StudyQuestion> results = [];
  List<Map<String, dynamic>> lessons = [];
  Timer? debounce;
  bool busy = false;
  bool searchFailed = false;
  String query = '';
  int generation = 0;
  void search(String text) {
    debounce?.cancel();
    final g = ++generation;
    final normalized = text.trim();
    setState(() {
      query = text;
      searchFailed = false;
      busy = normalized.isNotEmpty;
      if (normalized.isEmpty) {
        results = [];
        lessons = [];
      }
    });
    if (normalized.isEmpty) return;
    debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!mounted || g != generation) return;
      final app = ref.read(appProvider);
      try {
        final found = await app.repo.questions(search: normalized, limit: 40);
        if (mounted && g == generation) {
          setState(() {
            results = found;
            lessons = app
                .items('lessons')
                .where(
                  (l) => '${l['title']} ${l['body']} ${l['category']}'
                      .toLowerCase()
                      .contains(normalized.toLowerCase()),
                )
                .toList();
          });
        }
      } catch (_) {
        if (mounted && g == generation) {
          setState(() {
            searchFailed = true;
            results = [];
            lessons = [];
          });
        }
      } finally {
        if (mounted && g == generation) setState(() => busy = false);
      }
    });
  }

  @override
  void dispose() {
    generation++;
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: Text(app.t('Search'))),
      body: PageBody(
        children: [
          TextField(
            autofocus: true,
            onChanged: search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: app.t('Japanese, kana, grammar, or a keyword…'),
            ),
          ),
          const SizedBox(height: 20),
          if (busy) const LinearProgressIndicator(),
          if (searchFailed)
            EmptyState(
              'Search unavailable',
              'Search could not be completed. Try again.',
              icon: Icons.search,
              action: 'Retry',
              onAction: () => search(query),
            )
          else if (query.trim().isEmpty)
            const EmptyState(
              'Find your next discovery',
              'Search downloaded questions and lessons in any available content language.',
              icon: Icons.search,
            )
          else ...[
            if (lessons.isNotEmpty) SectionTitle('Lessons'),
            ...lessons.map(
              (l) => ListTile(
                title: Text('${l['title']}'),
                subtitle: LocalizedText('${l['category']}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/lesson/${l['id']}'),
              ),
            ),
            SectionTitle('${results.length} ${app.t('questions')}'),
            ...results.map(
              (q) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SurfaceCard(
                  onTap: () => startStudy(
                    context,
                    app,
                    ids: [q.id],
                    exam: q.exam,
                    level: q.level,
                    count: 1,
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
                      const SizedBox(height: 8),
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
            if (results.isEmpty && lessons.isEmpty && !busy)
              const EmptyState(
                'No matching content',
                'Try a shorter keyword or download another collection.',
              ),
          ],
        ],
      ),
    );
  }
}
