import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_controller.dart';
import '../../core/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets.dart';
import '../../shared/localized_text.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  String exam = 'jlpt', level = 'N5';
  int goal = 20;
  DateTime? date;
  int step = 0;
  bool saving = false;
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final titles = [
      'Your next chapter\nstarts here.',
      'Choose your\nstarting point.',
      'Learn in your\nown language.',
      'A little,\nevery day.',
    ];
    return Scaffold(
      body: SafeArea(
        child: PageBody(
          children: [
            Row(
              children: [
                const LocalizedText(
                  'michi',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                  ),
                ),
                const SizedBox(width: 9),
                const LocalizedText(
                  '道',
                  style: TextStyle(color: MichiColors.orange, fontSize: 24),
                ),
                const Spacer(),
                Text(
                  '${step + 1} / 4',
                  style: const TextStyle(color: MichiColors.muted),
                ),
              ],
            ),
            if (step == 0) ...[
              const SizedBox(height: 20),
              DropdownButtonFormField<String>(
                key: const ValueKey('onboarding-language'),
                initialValue: app.language,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: app.t('App language'),
                  prefixIcon: const Icon(Icons.language),
                ),
                items: AppStrings.languageNames.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) app.set('language', value);
                },
              ),
            ],
            const SizedBox(height: 38),
            SizedBox(height: 130, child: CustomPaint(painter: _PathPainter())),
            const SizedBox(height: 24),
            LocalizedText(
              titles[step],
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: 12),
            LocalizedText(
              [
                'One thoughtful space to prepare for Japanese exams, work, and life.',
                'Pick a goal. You can change it or study another exam at any time.',
                'Japanese questions, with explanations that feel familiar.',
                'Build a routine that fits your life. No account needed to begin.',
              ][step],
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 28),
            if (step == 0)
              ...['jlpt', 'jpt', 'ssw', 'jft'].map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SurfaceCard(
                    onTap: () => setState(() => exam = e),
                    padding: const EdgeInsets.all(18),
                    color: exam == e
                        ? (Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xff384732)
                              : MichiColors.lime)
                        : null,
                    child: Row(
                      children: [
                        Icon(switch (e) {
                          'jlpt' => Icons.school_outlined,
                          'jpt' => Icons.insights_outlined,
                          'ssw' => Icons.work_outline,
                          _ => Icons.forum_outlined,
                        }),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                examLabel(e),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              LocalizedText(switch (e) {
                                'jlpt' => 'Japanese Language Proficiency Test',
                                'jpt' => 'Japanese Proficiency Test',
                                'ssw' => 'Workplace and industry preparation',
                                _ => 'Japanese for everyday life',
                              }),
                            ],
                          ),
                        ),
                        Icon(
                          exam == e
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 22,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (step == 1) ...[
              if (exam == 'jlpt')
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: ['N5', 'N4', 'N3', 'N2', 'N1']
                      .map(
                        (l) => ChoiceChip(
                          label: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(l),
                          ),
                          selected: level == l,
                          onSelected: (_) => setState(() => level = l),
                        ),
                      )
                      .toList(),
                )
              else
                SurfaceCard(
                  child: Text(
                    app.tf(
                      '{exam} has its own vocabulary, reading, and practice track. Start with the original starter collection.',
                      {'exam': examLabel(exam)},
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              SurfaceCard(
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: DateTime.now().add(const Duration(days: 90)),
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 1095)),
                  );
                  if (d != null) setState(() => date = d);
                },
                child: Row(
                  children: [
                    const Icon(Icons.calendar_month_outlined),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LocalizedText(
                        date == null
                            ? 'Add your exam date (optional)'
                            : '${date!.year}/${date!.month}/${date!.day}',
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ],
            if (step == 2)
              RadioGroup<String>(
                groupValue: app.language,
                onChanged: (v) async {
                  if (v == null) return;
                  await app.set('language', v);
                },
                child: Column(
                  children: AppStrings.languageNames.entries
                      .map(
                        (e) => RadioListTile<String>(
                          value: e.key,
                          title: Text(e.value),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (step == 3) ...[
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [10, 20, 30, 45, 60]
                    .map(
                      (m) => ChoiceChip(
                        label: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Text(app.tf('{minutes} min', {'minutes': m})),
                        ),
                        selected: goal == m,
                        onSelected: (_) => setState(() => goal = m),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 24),
              SurfaceCard(
                color: Theme.of(context).brightness == Brightness.dark
                    ? null
                    : const Color(0xffedf2e3),
                child: Row(
                  children: [
                    Icon(
                      app.requireInternet
                          ? Icons.cloud_outlined
                          : Icons.offline_bolt_outlined,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LocalizedText(
                        app.requireInternet
                            ? 'Learn online with original questions and lessons. Connect your Google account to sync your progress.'
                            : 'Your starter lessons are included. Study offline, then connect an account when you are ready.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 32),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (step < 3) {
                        setState(() => step++);
                      } else {
                        setState(() => saving = true);
                        await app.finishOnboarding(
                          exam: exam,
                          level: level,
                          language: app.language,
                          goal: goal,
                          date: date,
                        );
                        if (context.mounted) context.go('/home');
                      }
                    },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(step == 3 ? app.t('Start learning') : app.t('Continue')),
                  const SizedBox(width: 10),
                  const Icon(Icons.arrow_forward, size: 19),
                ],
              ),
            ),
            if (step > 0)
              TextButton(
                onPressed: () => setState(() => step--),
                child: Text(app.t('Back')),
              ),
            const SizedBox(height: 16),
            const LocalizedText(
              'Independent preparation. Real progress.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MichiColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = MichiColors.lime
      ..style = PaintingStyle.stroke
      ..strokeWidth = 34
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(18, size.height - 20)
      ..cubicTo(
        size.width * .25,
        20,
        size.width * .44,
        size.height + 35,
        size.width * .65,
        35,
      )
      ..quadraticBezierTo(size.width * .82, -20, size.width - 15, 35);
    canvas.drawPath(path, paint);
    canvas.drawCircle(
      Offset(size.width - 40, 30),
      19,
      Paint()..color = MichiColors.orange,
    );
    canvas.drawCircle(
      Offset(size.width - 40, 30),
      6,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
