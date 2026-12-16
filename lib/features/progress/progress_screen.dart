import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/models.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';
import '../practice/session_screen.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final s = app.stats;
    if (s == null) return const Center(child: CircularProgressIndicator());
    final readiness = (s.accuracy * min(1, s.total / 200) * 100).round();
    return PageBody(
      children: [
        JourneyOverview(stats: s),
        SectionTitle('Your practice trend'),
        SurfaceCard(
          child: s.history.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: LocalizedText(
                    'Complete a practice session to start your trend.',
                  ),
                )
              : Column(
                  children: [
                    SizedBox(
                      height: 160,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _TrendPainter(
                          s.history.reversed
                              .map(
                                (e) => e.total == 0 ? 0.0 : e.correct / e.total,
                              )
                              .toList()
                              .take(12)
                              .toList(),
                          Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const LocalizedText(
                      'Raw accuracy per session · oldest to newest',
                      style: TextStyle(fontSize: 11, color: MichiColors.muted),
                    ),
                  ],
                ),
        ),
        SectionTitle('Your skills'),
        if (s.categoryAccuracy.isEmpty)
          const SurfaceCard(
            child: LocalizedText(
              'Your topic breakdown will appear after your first practice.',
            ),
          )
        else
          ...s.categoryAccuracy.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SurfaceCard(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(categoryIcon(e.key), size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(e.key)),
                        Text(
                          '${(e.value * 100).round()}%',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: e.value,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ],
                ),
              ),
            ),
          ),
        SectionTitle('Study Readiness Estimate'),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.total < 20
                    ? 'Gathering your study picture'
                    : '$readiness% practice indicator',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              const LocalizedText(
                'Formula: raw accuracy × min(questions answered ÷ 200, 1). This measures activity and accuracy in your installed practice content. It does not predict passing or reproduce an official exam score.',
              ),
            ],
          ),
        ),
        SectionTitle('Milestones'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            Pill(
              'First practice',
              icon: s.total > 0 ? Icons.check_circle : Icons.circle_outlined,
            ),
            Pill(
              '100 questions',
              icon: s.total >= 100 ? Icons.check_circle : Icons.circle_outlined,
            ),
            Pill(
              '7-day streak',
              icon: s.streak >= 7 ? Icons.check_circle : Icons.circle_outlined,
            ),
            Pill(
              '1,000 questions',
              icon: s.total >= 1000
                  ? Icons.check_circle
                  : Icons.circle_outlined,
            ),
          ],
        ),
        SectionTitle(
          'Your exam history',
          action: 'View all',
          onAction: () => context.push('/history'),
        ),
        if (s.history.isEmpty)
          const SurfaceCard(
            child: LocalizedText('Your completed sessions will be saved here.'),
          )
        else
          ...s.history
              .take(4)
              .map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SurfaceCard(
                    onTap: () => context.push('/results/${e.id}'),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.assignment_outlined,
                          color: MichiColors.orange,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.title,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                '${examLabel(e.exam)} ${e.level} · ${e.startedAt.month}/${e.startedAt.day}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${e.correct}/${e.total}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => context.push('/leaderboard'),
          icon: const Icon(Icons.emoji_events_outlined),
          label: const LocalizedText('Weekly community leaderboard'),
        ),
      ],
    );
  }
}

class JourneyOverview extends ConsumerWidget {
  const JourneyOverview({super.key, required this.stats});

  final StudyStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final s = stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 14),
        Text(
          app.t('Look how far\nyou can go.'),
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 12),
        const LocalizedText('Every small effort leaves a mark.'),
        const SizedBox(height: 24),
        SurfaceCard(
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xff303d2b)
              : MichiColors.lime,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Pill('YOUR JOURNEY'),
                    const SizedBox(height: 14),
                    Text(
                      'Level ${s.xp ~/ 200 + 1}',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Text(
                      '${s.xp} total XP · ${200 - s.xp % 200} to the next level',
                    ),
                    const SizedBox(height: 14),
                    LinearProgressIndicator(
                      value: (s.xp % 200) / 200,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              const Icon(
                Icons.eco_outlined,
                size: 62,
                color: MichiColors.green,
              ),
            ],
          ),
        ),
        SectionTitle('Your effort, in numbers'),
        LayoutBuilder(
          builder: (context, c) => GridView(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent:
                  140 +
                  130 *
                      (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(
                        0,
                        2,
                      ),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _Metric('${s.total}', 'Questions answered', Icons.edit_note),
              _Metric(
                '${(s.accuracy * 100).round()}%',
                'Practice accuracy',
                Icons.check_circle_outline,
              ),
              _Metric(
                '${s.minutes} min',
                'Recorded study time',
                Icons.schedule,
              ),
              _Metric(
                '${s.streak} ${s.streak == 1 ? 'day' : 'days'}',
                'Meaningful study streak',
                Icons.local_fire_department_outlined,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label, this.icon);
  final String value, label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Icon(icon, size: 21, color: MichiColors.orange),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value, style: Theme.of(context).textTheme.titleLarge),
              Text(label, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.values, this.line);
  final List<double> values;
  final Color line;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (int i = 0; i < 4; i++) {
      final y = i * size.height / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final bar = size.width / max(values.length, 1);
    for (int i = 0; i < values.length; i++) {
      final height = values[i] * size.height;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * bar + bar * .18,
            size.height - height,
            bar * .64,
            max(3, height),
          ),
          const Radius.circular(5),
        ),
        Paint()
          ..color = i == values.length - 1
              ? MichiColors.orange
              : MichiColors.green.withValues(alpha: .35),
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.values != values;
}

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(appProvider).stats?.history ?? [];
    return Scaffold(
      appBar: AppBar(title: const LocalizedText('Exam history')),
      body: PageBody(
        children: [
          if (history.isEmpty)
            const EmptyState(
              'Your story starts here',
              'Complete a practice session or timed test to see your results.',
            )
          else
            ...history.map(
              (h) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SurfaceCard(
                  onTap: () => context.push('/results/${h.id}'),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(h.title),
                    subtitle: Text(
                      '${h.startedAt.year}/${h.startedAt.month}/${h.startedAt.day} · ${examLabel(h.exam)} ${h.level} · ${h.durationSeconds ~/ 60} min',
                    ),
                    trailing: Text('${h.correct}/${h.total}'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class PlannerScreen extends ConsumerWidget {
  const PlannerScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final categories = app.exam == 'ssw'
        ? ['Vocabulary', 'Safety', 'Reading', 'Listening']
        : ['Vocabulary', 'Grammar', 'Reading', 'Listening'];
    final weights = categories
        .map((c) => 1.0 + (1 - (app.stats?.categoryAccuracy[c] ?? .75)))
        .toList();
    final sum = weights.reduce((a, b) => a + b);
    final allocations = weights
        .map((w) => (app.goal * w / sum).floor())
        .toList();
    allocations[0] += app.goal - allocations.reduce((a, b) => a + b);
    final days = app.examDate?.difference(DateTime.now()).inDays;
    return Scaffold(
      appBar: AppBar(title: const LocalizedText('Study planner')),
      body: PageBody(
        children: [
          LocalizedText(
            'Give your goal\na little structure.',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 12),
          const LocalizedText(
            'A balanced plan, with a little more time for the skills you find difficult.',
          ),
          SectionTitle('Your target'),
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
          const SizedBox(height: 20),
          SurfaceCard(
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate:
                    app.examDate ??
                    DateTime.now().add(const Duration(days: 90)),
                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                lastDate: DateTime.now().add(const Duration(days: 1095)),
              );
              if (d != null) await app.set('examDate', d.toIso8601String());
            },
            child: Row(
              children: [
                const Icon(Icons.calendar_month_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    app.examDate == null
                        ? 'Set your exam date'
                        : '${app.examDate!.year}/${app.examDate!.month}/${app.examDate!.day} · ${max(0, (days ?? 0) + 1)} days remaining',
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          SectionTitle('Daily study time'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [10, 20, 30, 45, 60]
                .map(
                  (m) => ChoiceChip(
                    label: Text('$m min'),
                    selected: app.goal == m,
                    onSelected: (_) => app.set('goal', m),
                  ),
                )
                .toList(),
          ),
          SectionTitle('A plan for today'),
          ...List.generate(
            categories.length,
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SurfaceCard(
                onTap: () => startStudy(
                  context,
                  app,
                  category: categories[i],
                  count: max(3, allocations[i] ~/ 2),
                ),
                child: Row(
                  children: [
                    Icon(
                      categoryIcon(categories[i]),
                      color: MichiColors.orange,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        categories[i],
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '${allocations[i]} min',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 10),
                    const Icon(Icons.arrow_forward, size: 18),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const LocalizedText(
            'Time is divided by topic weight: 1 + (1 − your practice accuracy). Topics without data start at 75%. Rounded minutes always add up to your daily goal.',
            style: TextStyle(fontSize: 12, color: MichiColors.muted),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => context.push('/notifications'),
            icon: const Icon(Icons.notifications_none),
            label: const LocalizedText('Set a daily reminder'),
          ),
        ],
      ),
    );
  }
}
