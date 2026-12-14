import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/downloads/question_sets.dart';
import 'package:michi/features/downloads/question_sets_screen.dart';
import 'package:michi/features/practice/practice_screen.dart';
import 'package:michi/features/practice/question_renderer.dart';
import 'package:michi/features/practice/session_screen.dart';

import 'support/guest_test_support.dart';

Future<GuestFixture> _mount(WidgetTester tester) async {
  final fixture = (await tester.runAsync(
    () => GuestFixture.create(onboarded: true),
  ))!;
  addTearDown(() => closeFixture(tester, fixture));
  await tester.pumpWidget(fixture.widget);
  await tester.pumpAndSettle();
  await pumpFuture(
    tester,
    startStudy(tester.element(find.byType(HomeScreen)), fixture.app, count: 5),
  );
  await _waitForCourse(tester, 'jlpt', level: 'N5');
  return fixture;
}

Future<void> _waitForCourse(
  WidgetTester tester,
  String exam, {
  String level = '',
}) async {
  await pumpUntil(tester, () {
    final renderers = find.byType(QuestionRenderer).evaluate();
    if (renderers.length != 1) return false;
    final q = (renderers.single.widget as QuestionRenderer).question;
    return q.exam == exam && (level.isEmpty || q.level == level);
  });
  await tester.pumpAndSettle();
}

Future<void> _chooseCourse(WidgetTester tester, String title) async {
  await tester.tap(find.byTooltip('Change course'));
  await pumpUntil(tester, () => find.text('JLPT N3').evaluate().isNotEmpty);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text(title));
  await tester.pump();
  await tester.tap(find.text(title));
}

void main() {
  testWidgets('starting an N3 downloaded set uses exact IDs and preserves N5', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    final before = (await pumpFuture(tester, fixture.repo.loadSession()))!;
    final library = QuestionSetLibrary(
      repository: fixture.repo,
      preferences: fixture.app.prefs,
      requireOnline: () async => true,
      loadMedia: (_) async {},
    );
    const track = QuestionSetTrack(exam: 'jlpt', level: 'N3');
    final sets = await pumpFuture(tester, library.load(track));
    final selected = sets.first;
    await pumpFuture(tester, library.download(selected));
    final router = GoRouter.of(tester.element(find.byType(SessionScreen)));
    router.go('/home');
    await pumpUntil(
      tester,
      () => find.byType(HomeScreen).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byType(HomeScreen))).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            const QuestionSetsScreen(track: track, title: 'JLPT N3'),
      ),
    );
    await pumpUntil(tester, () => find.text('Start set').evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start set').first);
    await _waitForCourse(tester, 'jlpt', level: 'N3');
    final active = (await pumpFuture(tester, fixture.repo.loadSession()))!;
    expect(active['questionIds'], selected.questionIds);
    expect(active['selectionKey'], selected.storageKey);
    expect(fixture.app.level, 'N3');
    expect(
      (await pumpFuture(
        tester,
        fixture.repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'),
      ))!['id'],
      before['id'],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('an N3 bookmark opens that question instead of resuming N5', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    final n3 = (await pumpFuture(
      tester,
      fixture.repo.questions(exam: 'jlpt', level: 'N3', limit: 1),
    )).single;
    await pumpFuture(tester, fixture.repo.toggleBookmark(n3.id));
    GoRouter.of(tester.element(find.byType(SessionScreen)))
        .go('/collection/bookmarks');
    await pumpUntil(tester, () => find.text(n3.prompt).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tapText(tester, n3.prompt);
    await _waitForCourse(tester, 'jlpt', level: 'N3');
    final active = (await pumpFuture(tester, fixture.repo.loadSession()))!;
    expect(active['questionIds'], [n3.id]);
    expect(active['selectionKey'], 'question:${n3.id}');
    expect(active['level'], 'N3');
    expect(find.text('Resume your study?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'in-quiz N5 to N3 and back preserves unanswered session and answers',
    (tester) async {
      final fixture = await _mount(tester);
      final original = (await pumpFuture(tester, fixture.repo.loadSession()))!;
      final renderer = tester.widget<QuestionRenderer>(
        find.byType(QuestionRenderer),
      );
      final selected = List<String>.from(renderer.question.correctAnswers);
      renderer.onChanged(selected);
      await tester.pump();
      await _chooseCourse(tester, 'JLPT N3');
      await _waitForCourse(tester, 'jlpt', level: 'N3');
      expect(find.text('Resume your study?'), findsNothing);
      final paused = (await pumpFuture(
        tester,
        fixture.repo.loadSessionForTrack(exam: 'jlpt', level: 'N5'),
      ))!;
      expect(paused['id'], original['id']);
      expect((paused['answers'] as Map)[renderer.question.id], selected);
      expect(await pumpFuture(tester, fixture.repo.history()), isEmpty);
      await _chooseCourse(tester, 'JLPT N5');
      await _waitForCourse(tester, 'jlpt', level: 'N5');
      final resumed = tester.widget<QuestionRenderer>(
        find.byType(QuestionRenderer),
      );
      expect(resumed.question.id, renderer.question.id);
      expect(resumed.answer, selected);
      expect(
        (await pumpFuture(tester, fixture.repo.loadSession()))!['id'],
        original['id'],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Practice N2 selection opens N2 despite unfinished N5', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    GoRouter.of(tester.element(find.byType(SessionScreen))).go('/practice');
    await pumpUntil(
      tester,
      () => find.byType(PracticeScreen).evaluate().isNotEmpty,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'N2'));
    await _waitForCourse(tester, 'jlpt', level: 'N2');
    final session = (await pumpFuture(tester, fixture.repo.loadSession()))!;
    for (final id in session['questionIds'] as List) {
      final q = await pumpFuture(tester, fixture.repo.question(id as String));
      expect(q!.level, 'N2');
      expect(q.exam, 'jlpt');
    }
    expect(fixture.app.level, 'N2');
    expect(find.text('Resume your study?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('in-quiz JFT and SSW selection filters by exam and industry', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    await _chooseCourse(tester, 'JFT-Basic');
    await _waitForCourse(tester, 'jft');
    final field = fixture.app
        .items('sswFields')
        .firstWhere(
          (field) => field['enabled'] != false && field['id'] == 'food-service',
        );
    await _chooseCourse(tester, 'SSW · ${field['title']}');
    await _waitForCourse(tester, 'ssw');
    final session = (await pumpFuture(tester, fixture.repo.loadSession()))!;
    expect(session['fieldId'], 'food-service');
    for (final id in session['questionIds'] as List) {
      final q = await pumpFuture(tester, fixture.repo.question(id as String));
      expect(q!.exam, 'ssw');
      expect(q.fieldId, 'food-service');
    }
    expect(fixture.app.exam, 'ssw');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'rapid Practice level taps keep course preference and quiz aligned',
    (tester) async {
      final fixture = await _mount(tester);
      GoRouter.of(tester.element(find.byType(SessionScreen))).go('/practice');
      await pumpUntil(
        tester,
        () => find.byType(PracticeScreen).evaluate().isNotEmpty,
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'N3'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'N2'));
      await _waitForCourse(tester, 'jlpt', level: 'N3');
      final session = (await pumpFuture(tester, fixture.repo.loadSession()))!;
      expect(session['level'], 'N3');
      expect(fixture.app.level, 'N3');
      expect(fixture.app.exam, 'jlpt');
      expect(find.byType(SessionScreen, skipOffstage: false), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('empty requested course does not replace or reopen old course', (
    tester,
  ) async {
    final fixture = await _mount(tester);
    final before = await pumpFuture(tester, fixture.repo.loadSession());
    await pumpFuture(
      tester,
      startStudy(
        tester.element(find.byType(SessionScreen)),
        fixture.app,
        exam: 'jlpt',
        level: 'N0',
        replaceRoute: true,
        resumeWithoutPrompt: true,
      ),
    );
    expect(await pumpFuture(tester, fixture.repo.loadSession()), before);
    expect(find.text('Resume your study?'), findsNothing);
    expect(
      find.text(
        'No questions in this selection. Choose another category or download more content.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
