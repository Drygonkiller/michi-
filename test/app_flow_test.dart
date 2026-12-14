import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/practice/question_renderer.dart';

import 'support/guest_test_support.dart';

void main() {
  testWidgets(
    'language changes update native locale and all five navigation labels',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      for (final language in ['ja', 'ne', 'hi', 'en']) {
        await tester.runAsync(() => fixture.app.set('language', language));
        await tester.pumpAndSettle();
        final context = tester.element(find.byType(HomeScreen));
        expect(Localizations.localeOf(context).languageCode, language);
        for (final label in [
          'Home',
          'Learn',
          'Practice',
          'Progress',
          'Profile',
        ]) {
          final destination = find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(fixture.app.t(label)),
          );
          expect(
            destination,
            findsWidgets,
            reason: '$language navigation should translate $label',
          );
        }
        expect(tester.takeException(), isNull);
      }
    },
  );
  testWidgets(
    'guest onboarding, five answered questions, submission and progress work at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final fixture = (await tester.runAsync(() => GuestFixture.create()))!;
      addTearDown(() => closeFixture(tester, fixture));
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      await completeOnboarding(tester);
      expect(fixture.app.onboarded, isTrue);
      expect(fixture.app.gateway.configured, isFalse);
      expect(tester.takeException(), isNull);
      await completeFiveQuestionPractice(tester, fixture);
      final close = find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.close),
      );
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.text('Look how far\nyou can go.'), findsOneWidget);
      expect(find.text('Questions answered'), findsOneWidget);
      expect(fixture.app.stats?.total, 5);
      expect(fixture.app.stats?.accuracy, 1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('home remains readable at a 360px viewport with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final fixture = (await tester.runAsync(
      () => GuestFixture.create(onboarded: true),
    ))!;
    addTearDown(() => closeFixture(tester, fixture));
    await tester.pumpWidget(fixture.widget);
    await tester.pumpAndSettle();
    expect(find.text('Small steps.\nA world of possibility.'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Quick practice'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Quick practice'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'resuming an expired timed session auto-submits once and clears the saved session',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      final q = (await tester.runAsync(
        () => fixture.repo.questions(
          exam: 'jlpt',
          level: 'N5',
          category: 'Vocabulary',
          limit: 1,
        ),
      ))!.single;
      final started = DateTime.now().subtract(const Duration(minutes: 3));
      await tester.runAsync(
        () => fixture.repo.saveSession({
          'id': 'expired-session-test',
          'title': 'Timed practice',
          'exam': 'jlpt',
          'level': 'N5',
          'mode': 'timed',
          'questionIds': [q.id],
          'answers': <String, dynamic>{},
          'checked': <String>[],
          'index': 0,
          'startedAt': started.toIso8601String(),
          'deadline': started.add(const Duration(minutes: 1)).toIso8601String(),
        }),
      );
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(HomeScreen))).push('/session');
      await pumpUntil(
        tester,
        () =>
            find.byType(QuestionRenderer).evaluate().isNotEmpty ||
            find.text('Your results').evaluate().isNotEmpty,
      );
      if (find.byType(QuestionRenderer).evaluate().isNotEmpty) {
        expect(
          tester.widget<QuestionRenderer>(find.byType(QuestionRenderer)).locked,
          isTrue,
          reason: 'An expired deadline must lock answering controls while results are saved',
        );
      }
      await pumpUntil(
        tester,
        () => find.text('Your results').evaluate().isNotEmpty,
      );
      final history = await pumpFuture(tester, fixture.repo.history());
      expect(history.length, 1);
      expect(history.single.id, 'expired-session-test');
      expect(history.single.correct, 0);
      expect(history.single.skipped, 1);
      expect(await pumpFuture(tester, fixture.repo.loadSession()), isNull);
      expect(find.byType(QuestionRenderer), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
      expect((await pumpFuture(tester, fixture.repo.history())).length, 1);
    },
  );
  testWidgets(
    'resumed session and result review retain the shuffled choice order',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      final q = (await tester.runAsync(
        () => fixture.repo.questions(
          exam: 'jlpt',
          level: 'N5',
          category: 'Vocabulary',
          limit: 1,
        ),
      ))!.single;
      final order = q.options.reversed.map((o) => o.id).toList();
      await tester.runAsync(
        () => fixture.repo.saveSession({
          'id': 'stable-session-test',
          'title': 'Quick practice',
          'exam': 'jlpt',
          'level': 'N5',
          'mode': 'study',
          'questionIds': [q.id],
          'answers': {q.id: q.correctAnswers},
          'optionOrder': {q.id: order},
          'checked': [q.id],
          'index': 0,
          'startedAt': DateTime.now().toIso8601String(),
          'deadline': null,
        }),
      );
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
      router.push('/session');
      await pumpUntil(
        tester,
        () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
      );
      var displayed = tester.widget<QuestionRenderer>(
        find.byType(QuestionRenderer),
      );
      expect(displayed.optionOrder, order);
      expect(displayed.answer, q.correctAnswers);
      router.go('/home');
      await pumpUntil(
        tester,
        () => find.byType(HomeScreen).evaluate().isNotEmpty,
      );
      router.push('/session');
      await pumpUntil(
        tester,
        () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
      );
      displayed = tester.widget<QuestionRenderer>(
        find.byType(QuestionRenderer),
      );
      expect(displayed.optionOrder, order);
      expect(displayed.answer, q.correctAnswers);
      await tapText(tester, 'Finish & see results');
      await tapText(tester, 'Submit');
      await pumpUntil(
        tester,
        () => find.text('Your results').evaluate().isNotEmpty,
      );
      final result = (await pumpFuture(tester, fixture.repo.history())).single;
      expect(result.correct, 1);
      expect(result.optionOrder[q.id], order);
      expect(await pumpFuture(tester, fixture.repo.loadSession()), isNull);
      final review = find.byType(ExpansionTile);
      await tester.scrollUntilVisible(
        review,
        240,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(review);
      await tester.pumpAndSettle();
      displayed = tester.widget<QuestionRenderer>(
        find.byType(QuestionRenderer),
      );
      expect(displayed.optionOrder, order);
      expect(displayed.answer, q.correctAnswers);
      expect(displayed.locked, isTrue);
      expect(displayed.revealed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'expired mock section advances to its next saved boundary and locks previous questions',
    (tester) async {
      final fixture = (await tester.runAsync(
        () => GuestFixture.create(onboarded: true),
      ))!;
      addTearDown(() => closeFixture(tester, fixture));
      final questions = (await tester.runAsync(
        () => fixture.repo.questions(
          exam: 'jlpt',
          level: 'N5',
          category: 'Vocabulary',
          limit: 12,
        ),
      ))!;
      final sectionQuestions = questions
          .where((q) => ['single', 'vocabulary'].contains(q.type))
          .take(2)
          .toList();
      final started = DateTime.now().subtract(const Duration(minutes: 3));
      final firstDeadline = started.add(const Duration(minutes: 1));
      await tester.runAsync(
        () => fixture.repo.saveSession({
          'id': 'section-boundary-test',
          'title': 'Mock examination',
          'exam': 'jlpt',
          'level': 'N5',
          'mode': 'mock',
          'questionIds': sectionQuestions.map((q) => q.id).toList(),
          'answers': <String, dynamic>{},
          'optionOrder': {
            for (final q in sectionQuestions)
              q.id: q.options.reversed.map((o) => o.id).toList(),
          },
          'checked': <String>[],
          'index': 0,
          'sectionIndex': 0,
          'sections': [
            {
              'title': 'First section',
              'startIndex': 0,
              'endIndex': 1,
              'minutes': 1,
            },
            {
              'title': 'Second section',
              'startIndex': 1,
              'endIndex': 2,
              'minutes': 5,
            },
          ],
          'startedAt': started.toIso8601String(),
          'deadline': firstDeadline.toIso8601String(),
        }),
      );
      await tester.pumpWidget(fixture.widget);
      await tester.pumpAndSettle();
      GoRouter.of(tester.element(find.byType(HomeScreen))).push('/session');
      await pumpUntil(tester, () {
        final renderer = find.byType(QuestionRenderer);
        return renderer.evaluate().isNotEmpty &&
            tester.widget<QuestionRenderer>(renderer).question.id ==
                sectionQuestions[1].id &&
            !tester.widget<QuestionRenderer>(renderer).locked;
      });
      final saved = (await pumpFuture(tester, fixture.repo.loadSession()))!;
      expect(saved['sectionIndex'], 1);
      expect(saved['index'], 1);
      expect(
        saved['deadline'],
        firstDeadline.add(const Duration(minutes: 5)).toIso8601String(),
      );
      await tester.scrollUntilVisible(
        find.text('Previous'),
        250,
        scrollable: pageScrollable,
      );
      final previous = tester.widget<TextButton>(
        find.ancestor(
          of: find.text('Previous'),
          matching: find.byType(TextButton),
        ),
      );
      expect(previous.onPressed, isNull);
      await tester.tap(find.byIcon(Icons.grid_view_outlined));
      await tester.pumpAndSettle();
      final navigator = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(OutlinedButton),
      );
      expect(tester.widget<OutlinedButton>(navigator.at(0)).onPressed, isNull);
      expect(
        tester.widget<OutlinedButton>(navigator.at(1)).onPressed,
        isNotNull,
      );
      Navigator.of(tester.element(find.byType(BottomSheet))).pop();
      await tester.pumpAndSettle();
      final q = sectionQuestions[1];
      await tapText(
        tester,
        q.options.firstWhere((o) => o.id == q.correctAnswers.single).text,
      );
      await tapText(tester, 'Finish & see results');
      await tapText(tester, 'Submit');
      await pumpUntil(
        tester,
        () => find.text('Your results').evaluate().isNotEmpty,
      );
      final result = (await pumpFuture(tester, fixture.repo.history())).single;
      expect(result.correct, 1);
      expect(result.skipped, 1);
      expect(result.questionIds, sectionQuestions.map((q) => q.id).toList());
      expect((await pumpFuture(tester, fixture.repo.stats())).total, 1);
      expect(await pumpFuture(tester, fixture.repo.loadSession()), isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
