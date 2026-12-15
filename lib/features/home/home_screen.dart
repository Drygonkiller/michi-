import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/content_bank.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../practice/session_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    final stats = app.stats;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
        ? 'Good afternoon'
        : 'Good evening';
    final today = stats?.today ?? 0;
    final dailyTarget = (app.goal / 2).ceil().clamp(5, 30);
    final weak = stats?.categoryAccuracy.entries.toList() ?? [];
    weak.sort((a, b) => a.value.compareTo(b.value));
    final days = app.examDate?.difference(DateTime.now()).inDays;
    return RefreshIndicator(
      onRefresh: app.refresh,
      child: PageBody(
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'michi',
                        style: TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.7,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '道',
                        style: TextStyle(
                          color: MichiColors.orange,
                          fontSize: 23,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: app.t('Search'),
                onPressed: () => context.push('/search'),
                icon: const Icon(Icons.search),
              ),
              IconButton(
                tooltip: app.t('Notifications'),
                onPressed: () => context.push('/notifications'),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            '${app.t(greeting)}, ${app.name.split(' ').first}.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            app.t('Small steps.\nA world of possibility.'),
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 23),
          SurfaceCard(
            color: Theme.of(context).brightness == Brightness.dark
                ? const Color(0xff303d2b)
                : MichiColors.lime,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  runSpacing: 8,
                  spacing: 12,
                  children: [
                    Pill(
                      app.target,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xff46573d)
                          : Colors.white.withValues(alpha: .7),
                    ),
                    InkWell(
                      onTap: () => context.push('/planner'),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_today_outlined, size: 14),
                            const SizedBox(width: 5),
                            Text(
                              days == null
                                  ? app.t('Set exam date')
                                  : app.tf('{days} days to go', {
                                      'days': days < 0 ? 0 : days + 1,
                                    }),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            app.t('Your daily momentum'),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 7),
                          Text(
                            '$today / $dailyTarget ${app.t('questions today')}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    if (!app.useBundledQuestions) ...[
                      const SizedBox(width: 14),
                      ProgressRing(
                        value: today / dailyTarget,
                        label:
                            '${(today / dailyTarget * 100).clamp(0, 100).round()}%',
                        size: 84,
                      ),
                    ],
                  ],
                ),
                if (app.useBundledQuestions) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: (today / dailyTarget).clamp(0.0, 1.0),
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () =>
                      startStudy(context, app, mode: 'daily', count: 20),
                  child: Row(
                    children: [
                      Expanded(child: Text(app.t('Keep going'))),
                      const Icon(Icons.arrow_forward, size: 18),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  '${stats?.streak ?? 0}',
                  app.t('day streak'),
                  Icons.local_fire_department_outlined,
                  MichiColors.orange,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  '${stats?.xp ?? 0}',
                  app.t('total XP'),
                  Icons.bolt_outlined,
                  MichiColors.green,
                ),
              ),
            ],
          ),
          if (app.useBundledQuestions) ...[
            SectionTitle(app.t('Your study tracks')),
            const ExamCards(),
          ] else ...[
            SectionTitle(
              app.t('Your learning path'),
              action: app.t('Explore'),
              onAction: () => context.go('/learn'),
            ),
            SurfaceCard(
              onTap: () => context.push('/exam/${app.exam}'),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      app.exam == 'jlpt' ? app.level : '道',
                      style: const TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${app.target} ${app.t('preparation')}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          app.t(
                            app.exam == 'ssw'
                                ? 'Workplace Japanese · skills · safety'
                                : 'Vocabulary · grammar · reading',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: stats == null || stats.total == 0
                              ? 0
                              : (stats.total / 100).clamp(0, 1),
                          minHeight: 4,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.arrow_forward_rounded, size: 20),
                ],
              ),
            ),
          ],
          SectionTitle(app.t('Make time for a little Japanese')),
          LayoutBuilder(
            builder: (context, c) => GridView(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: c.maxWidth > 550 ? 3 : 2,
                mainAxisExtent:
                    140 +
                    140 *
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
                _QuickCard(
                  'Quick practice',
                  '5 minutes',
                  Icons.edit_outlined,
                  () => startStudy(context, app, count: 5),
                ),
                _QuickCard(
                  'Flashcards',
                  'Learn & recall',
                  Icons.style_outlined,
                  () => context.push('/flashcards'),
                ),
                _QuickCard(
                  'Mistake notebook',
                  'Turn errors into growth',
                  Icons.history_edu_outlined,
                  () => context.push('/collection/mistakes'),
                ),
                _QuickCard(
                  'Study planner',
                  'A routine for you',
                  Icons.event_note_outlined,
                  () => context.push('/planner'),
                ),
              ],
            ),
          ),
          if (weak.isNotEmpty) ...[
            SectionTitle(app.t('A little extra attention')),
            SurfaceCard(
              onTap: () =>
                  startStudy(context, app, category: weak.first.key, count: 10),
              child: Row(
                children: [
                  Icon(categoryIcon(weak.first.key), color: MichiColors.orange),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.tf('Focus on {topic}', {
                            'topic': app.t(weak.first.key),
                          }),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          app.tf(
                            '{accuracy}% practice accuracy · review 10 questions',
                            {'accuracy': (weak.first.value * 100).round()},
                          ),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward, size: 20),
                ],
              ),
            ),
          ],
          if (!app.useBundledQuestions) ...[
            const SizedBox(height: 26),
            SurfaceCard(
              color: Theme.of(context).brightness == Brightness.dark
                  ? null
                  : const Color(0xffeef0e9),
              onTap: () => context.push('/downloads'),
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    app.requireInternet
                        ? Icons.cloud_outlined
                        : Icons.offline_pin_outlined,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      app.requireInternet
                          ? '${app.t('Online question library')} · ${app.onlineQuestionCount} ${app.t('questions')}'
                          : app.gateway.configured
                          ? 'Downloaded lessons stay with you, even offline.'
                          : 'Starter collection installed · ready to study offline',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '自分のペースで、一歩ずつ。',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class ExamCards extends ConsumerWidget {
  const ExamCards({super.key});

  static const jlptLevels = [
    BankCourse.n5,
    BankCourse.n4,
    BankCourse.n3,
    BankCourse.n2,
    BankCourse.n1,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExamCardTitle(
                title: app.t('JLPT'),
                icon: Icons.menu_book_outlined,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final course in jlptLevels)
                    ActionChip(
                      label: Text(course.slug.toUpperCase()),
                      tooltip: course.title,
                      onPressed: () => context.push('/study/${course.slug}'),
                    ),
                ],
              ),
            ],
          ),
        ),
        for (final (course, icon) in const [
          (BankCourse.jpt, Icons.hearing_outlined),
          (BankCourse.jft, Icons.chat_bubble_outline_rounded),
          (BankCourse.ssw, Icons.work_outline_rounded),
        ]) ...[
          const SizedBox(height: 10),
          SurfaceCard(
            onTap: () => context.push('/study/${course.slug}'),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: _ExamCardTitle(title: course.title, icon: icon),
                ),
                const Icon(Icons.chevron_right_rounded, size: 20),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ExamCardTitle extends StatelessWidget {
  const _ExamCardTitle({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 22, color: Theme.of(context).colorScheme.secondary),
      const SizedBox(width: 12),
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label, this.icon, this.color);
  final String value, label;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => SurfaceCard(
    padding: const EdgeInsets.all(17),
    child: Row(
      children: [
        Icon(icon, color: color, size: 25),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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

class _QuickCard extends ConsumerWidget {
  const _QuickCard(this.title, this.subtitle, this.icon, this.onTap);
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) => SurfaceCard(
    onTap: onTap,
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Icon(icon, size: 25, color: MichiColors.orange),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ref.watch(appProvider).t(title),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                ref.watch(appProvider).t(subtitle),
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
