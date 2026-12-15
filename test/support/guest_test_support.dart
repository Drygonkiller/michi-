import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/core/models.dart';
import 'package:michi/features/practice/question_renderer.dart';
import 'package:michi/main.dart';
import 'package:michi/shared/widgets.dart';

class GuestFixture {
  GuestFixture(this.repo, this.app);
  final StudyRepository repo;
  final AppController app;
  static Future<GuestFixture> create({
    bool onboarded = false,
    StudyDatabase? database,
    bool useBundledQuestions = false,
  }) async {
    await _loadFonts();
    SharedPreferences.setMockInitialValues({
      'onboarded': onboarded,
      'theme': 'Light',
    });
    final prefs = await SharedPreferences.getInstance();
    final repo = StudyRepository(
      database: database ?? StudyDatabase.forTesting(NativeDatabase.memory()),
    );
    await repo.initialize();
    final app = AppController(
      repo,
      FirebaseGateway(repo, remoteQuestionContentEnabled: !useBundledQuestions),
      prefs,
      useBundledQuestions: useBundledQuestions,
    );
    await app.load();
    return GuestFixture(repo, app);
  }

  Widget get widget => ProviderScope(
    overrides: [appProvider.overrideWith((ref) => app)],
    child: const MichiApp(),
  );
}

Future<void>? _fonts;
Future<void> _loadFonts() => _fonts ??= () async {
  for (final family in {
    'MichiSans': 'DMSans',
    'NotoSansJP': 'NotoSansJP',
    'NotoSansDevanagari': 'NotoSansDevanagari',
  }.entries) {
    final loader = FontLoader(family.key)
      ..addFont(rootBundle.load('assets/fonts/${family.value}.ttf'));
    await loader.load();
  }
}();

Future<void> closeFixture(WidgetTester tester, GuestFixture fixture) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await pumpFuture(tester, fixture.repo.close());
}

/// SQLite callbacks may finish in real asynchronous time while Flutter frame
/// callbacks wait in the fake clock. Drive both clocks instead of waiting for a
/// repository operation behind an unpumped autosave callback.
Future<T> pumpFuture<T>(WidgetTester tester, Future<T> future) async {
  var completed = false;
  T? result;
  Object? error;
  future.then(
    (value) {
      result = value;
      completed = true;
    },
    onError: (Object e) {
      error = e;
      completed = true;
    },
  );
  await pumpUntil(tester, () => completed);
  if (error != null) throw error!;
  return result as T;
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  int limit = 150,
}) async {
  for (var i = 0; i < limit; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 40));
    if (condition()) return;
  }
  fail(
    'Expected app state did not arrive within ${limit * 40} simulated milliseconds.',
  );
}

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      280,
      scrollable: pageScrollable,
      maxScrolls: 30,
    );
  } else {
    await tester.ensureVisible(finder.last);
  }
  // ensureVisible updates the scroll position before the render boxes receive
  // their new coordinates. Lay out that frame before calculating a tap point.
  await tester.pump();
  await tester.tap(finder.last);
  await tester.pump(const Duration(milliseconds: 250));
}

Finder get pageScrollable => find
    .descendant(
      of: find.byType(PageBody).last,
      matching: find.byType(Scrollable),
    )
    .first;

Future<void> completeOnboarding(WidgetTester tester) async {
  expect(find.text('Your next chapter\nstarts here.'), findsOneWidget);
  for (var i = 0; i < 3; i++) {
    await tapText(tester, 'Continue');
  }
  await tapText(tester, 'Start learning');
  await pumpUntil(
    tester,
    () => find
        .text('Small steps.\nA world of possibility.')
        .evaluate()
        .isNotEmpty,
  );
}

Future<void> answerCurrentQuestion(
  WidgetTester tester,
  GuestFixture fixture,
) async {
  final renderer = find.byType(QuestionRenderer);
  final q = tester.widget<QuestionRenderer>(renderer).question;
  if (q.type == 'fill') {
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, q.correctAnswers.first);
  } else if (q.type == 'ordering') {
    // The renderer's accessible confirmation lets the learner explicitly accept
    // the shown sequence. Other permutations are covered in renderer tests.
    final displayed = tester.widget<QuestionRenderer>(renderer);
    final order = List<String>.from(
      displayed.answer.isNotEmpty
          ? displayed.answer
          : displayed.optionOrder ?? q.options.map((o) => o.id).toList(),
    );
    for (var i = 0; i < q.correctAnswers.length; i++) {
      final from = order.indexOf(q.correctAnswers[i]);
      if (from == i) continue;
      final list = tester.widget<ReorderableListView>(
        find.byType(ReorderableListView),
      );
      if (list.onReorderItem != null) {
        list.onReorderItem!(from, i);
      } else {
        // Compatibility with the legacy callback supported by this renderer.
        // ignore: deprecated_member_use
        list.onReorder!(from, i > from ? i + 1 : i);
      }
      final moved = order.removeAt(from);
      order.insert(i, moved);
      await tester.pump();
    }
    if (find.text('Use this order').evaluate().isNotEmpty) {
      await tapText(tester, 'Use this order');
    }
  } else if (q.type == 'matching') {
    for (var i = 0; i < q.correctAnswers.length; i++) {
      final dropdown = find.byType(DropdownButtonFormField<String>).at(i);
      await tester.ensureVisible(dropdown);
      await tester.pump();
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      final text = q.options
          .firstWhere((o) => o.id == q.correctAnswers[i])
          .text;
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }
  } else {
    for (final id in q.correctAnswers) {
      await tapText(tester, q.options.firstWhere((o) => o.id == id).text);
    }
  }
  // Text entry updates the answer immediately, but its enabled Check button
  // needs a frame before the next tap can reach that new control state.
  await tester.pump();
  await tapText(tester, 'Check answer');
  Map<String, dynamic>? saved;
  for (var attempt = 0; attempt < 30; attempt++) {
    saved = await pumpFuture(tester, fixture.repo.loadSession());
    if ((saved?['checked'] as List?)?.contains(q.id) == true) break;
    await tester.pump(const Duration(milliseconds: 40));
  }
  expect(saved, isNotNull);
  expect((saved!['checked'] as List), contains(q.id));
  expect(
    scoreAnswer(q, List<String>.from((saved['answers'] as Map)[q.id] as List)),
    isTrue,
    reason:
        'Guest interaction must submit the actual correct answer for ${q.id}',
  );
}

Future<void> completeFiveQuestionPractice(
  WidgetTester tester,
  GuestFixture fixture, {
  Future<void> Function()? onFirstQuestion,
}) async {
  await tapText(tester, 'Quick practice');
  await pumpUntil(
    tester,
    () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
  );
  for (var i = 0; i < 5; i++) {
    await tester.scrollUntilVisible(
      find.text('QUESTION ${i + 1} OF 5'),
      -300,
      scrollable: pageScrollable,
    );
    expect(find.text('QUESTION ${i + 1} OF 5'), findsOneWidget);
    if (i == 0) await onFirstQuestion?.call();
    await answerCurrentQuestion(tester, fixture);
    await tapText(tester, i == 4 ? 'Finish & see results' : 'Next question');
    if (i < 4) {
      Map<String, dynamic>? next;
      for (var attempt = 0; attempt < 30; attempt++) {
        next = await pumpFuture(tester, fixture.repo.loadSession());
        if (next?['index'] == i + 1) break;
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(next?['index'], i + 1);
    }
  }
  expect(find.text('Finish this session?'), findsOneWidget);
  await tapText(tester, 'Submit');
  await pumpUntil(
    tester,
    () => find.text('Your results').evaluate().isNotEmpty,
  );
  expect(find.text('Estimated Practice Score'), findsOneWidget);
  final stats = await pumpFuture(tester, fixture.repo.stats());
  expect(stats.total, 5);
  expect(stats.correct, 5);
  expect(stats.streak, 0);
  expect(stats.history.single.total, 5);
}
