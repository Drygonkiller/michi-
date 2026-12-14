import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/home/home_screen.dart';
import 'package:michi/features/practice/practice_screen.dart';
import 'package:michi/features/practice/question_renderer.dart';
import 'package:michi/features/practice/session_screen.dart';
import 'package:michi/shared/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_test_support.dart';

class _ControlledRepository extends StudyRepository {
  _ControlledRepository()
    : super(database: StudyDatabase.forTesting(NativeDatabase.memory()));

  Completer<void>? sessionReadGate, sessionWriteGate, bookmarkGate, gradeGate;
  int sessionReads = 0,
      sessionWrites = 0,
      sessionCommits = 0,
      bookmarkReads = 0;
  int bookmarkReturns = 0, gradeCalls = 0, questionQueries = 0;
  bool failNextSessionWrite = false, failNextGrade = false;

  @override
  Future<Map<String, dynamic>?> loadSession() async {
    sessionReads++;
    await sessionReadGate?.future;
    return super.loadSession();
  }

  @override
  Future<void> saveSession(Map<String, dynamic> json) async {
    sessionWrites++;
    await sessionWriteGate?.future;
    if (failNextSessionWrite) {
      failNextSessionWrite = false;
      throw StateError('Simulated full device storage');
    }
    await super.saveSession(json);
    sessionCommits++;
  }

  @override
  Future<bool> isBookmarked(String id) async {
    bookmarkReads++;
    final result = await super.isBookmarked(id);
    await bookmarkGate?.future;
    bookmarkReturns++;
    return result;
  }

  @override
  Future<void> gradeReview(String id, int quality) async {
    gradeCalls++;
    await gradeGate?.future;
    if (failNextGrade) {
      failNextGrade = false;
      throw StateError('Simulated review write failure');
    }
    await super.gradeReview(id, quality);
  }

  @override
  Future<List<StudyQuestion>> questions({
    String? exam,
    String? level,
    String? category,
    String? fieldId,
    String? search,
    int limit = 50,
    bool mistakesOnly = false,
    bool bookmarksOnly = false,
    bool dueOnly = false,
    int offset = 0,
  }) {
    questionQueries++;
    return super.questions(
      exam: exam,
      level: level,
      category: category,
      fieldId: fieldId,
      search: search,
      limit: limit,
      mistakesOnly: mistakesOnly,
      bookmarksOnly: bookmarksOnly,
      dueOnly: dueOnly,
      offset: offset,
    );
  }
}

class _CountingConfigGateway extends FirebaseGateway {
  _CountingConfigGateway(super.repo);

  int configRequests = 0;
  final response = Completer<Map<String, dynamic>>();

  @override
  bool get configured => true;

  @override
  Future<Map<String, dynamic>> remoteExamConfig(String examId) {
    configRequests++;
    return response.future;
  }
}

Future<void>? _fonts;
Future<void> _loadFonts() => _fonts ??= () async {
  for (final font in {
    'MichiSans': 'DMSans',
    'NotoSansJP': 'NotoSansJP',
    'NotoSansDevanagari': 'NotoSansDevanagari',
  }.entries) {
    final loader = FontLoader(font.key)
      ..addFont(rootBundle.load('assets/fonts/${font.value}.ttf'));
    await loader.load();
  }
}();

Future<GuestFixture> _fixture(_ControlledRepository repo) async {
  await _loadFonts();
  SharedPreferences.setMockInitialValues({'onboarded': true, 'theme': 'Light'});
  await repo.initialize();
  final app = AppController(
    repo,
    FirebaseGateway(repo),
    await SharedPreferences.getInstance(),
  );
  await app.load();
  return GuestFixture(repo, app);
}

Future<GuestFixture> _mountFixture(
  WidgetTester tester,
  _ControlledRepository repo,
) async {
  final fixture = (await tester.runAsync(() => _fixture(repo)))!;
  addTearDown(() => closeFixture(tester, fixture));
  await tester.pumpWidget(fixture.widget);
  await tester.pumpAndSettle();
  return fixture;
}

Map<String, dynamic> _savedSession(StudyQuestion q, {bool timed = false}) {
  final started = DateTime.now();
  return {
    'id': 'delayed-session',
    'title': timed ? 'Timed practice' : 'Quick practice',
    'exam': 'jlpt',
    'level': 'N5',
    'mode': timed ? 'timed' : 'study',
    'questionIds': [q.id],
    'answers': <String, dynamic>{},
    'optionOrder': {q.id: q.options.map((option) => option.id).toList()},
    'checked': <String>[],
    'index': 0,
    'startedAt': started.toIso8601String(),
    'deadline': timed
        ? started.add(const Duration(minutes: 10)).toIso8601String()
        : null,
  };
}

Future<void> _openFlashcards(WidgetTester tester) async {
  final context = tester.element(find.byType(HomeScreen));
  GoRouter.of(context).push('/flashcards');
  await pumpUntil(
    tester,
    () => find.text('Reveal answer').evaluate().isNotEmpty,
  );
  await tapText(tester, 'Reveal answer');
  await tester.ensureVisible(find.text('Know it'));
  await tester.pump();
}

void main() {
  testWidgets('rapid starts create one saved session and one route', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    final fixture = await _mountFixture(tester, repo);
    final context = tester.element(find.byType(HomeScreen));
    final beforeReads = repo.sessionReads;
    repo.sessionReadGate = Completer<void>();
    final first = startStudy(context, fixture.app, count: 5);
    final second = startStudy(context, fixture.app, count: 5);
    await pumpUntil(tester, () => repo.sessionReads > beforeReads);
    expect(repo.sessionReads - beforeReads, 1);
    repo.sessionReadGate!.complete();
    await pumpFuture(tester, Future.wait([first, second]));
    await pumpUntil(
      tester,
      () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
    );
    expect(repo.sessionWrites, 1);
    expect(find.byType(SessionScreen, skipOffstage: false), findsOneWidget);
    expect(
      (await pumpFuture(tester, repo.loadSession()))!['questionIds'],
      hasLength(5),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid saved-session starts open only one resume dialog', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    final fixture = await _mountFixture(tester, repo);
    final q = (await pumpFuture(
      tester,
      repo.questions(exam: 'jlpt', level: 'N5', limit: 1),
    )).single;
    await pumpFuture(tester, repo.saveSession(_savedSession(q)));
    final context = tester.element(find.byType(HomeScreen));
    final first = startStudy(context, fixture.app);
    final second = startStudy(context, fixture.app);
    await pumpUntil(
      tester,
      () => find.text('Resume your study?').evaluate().isNotEmpty,
    );
    expect(
      find.text('Resume your study?', skipOffstage: false),
      findsOneWidget,
    );
    await tapText(tester, 'Resume');
    await pumpFuture(tester, Future.wait([first, second]));
    await pumpUntil(
      tester,
      () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
    );
    expect(find.byType(SessionScreen, skipOffstage: false), findsOneWidget);
    expect(repo.sessionWrites, 1);
  });

  testWidgets('a failed session creation releases the start lock for retry', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    final fixture = await _mountFixture(tester, repo);
    final context = tester.element(find.byType(HomeScreen));
    repo.failNextSessionWrite = true;
    await pumpFuture(tester, startStudy(context, fixture.app, count: 5));
    expect(await pumpFuture(tester, repo.loadSession()), isNull);
    await pumpFuture(tester, startStudy(context, fixture.app, count: 5));
    await pumpUntil(
      tester,
      () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
    );
    expect(repo.sessionWrites, 2);
    expect(find.byType(SessionScreen, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid flashcard grades save once and advance only one card', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    await _mountFixture(tester, repo);
    final cards = await pumpFuture(
      tester,
      repo.questions(exam: 'jlpt', level: 'N5', category: 'Vocabulary'),
    );
    expect(cards.length, greaterThan(1));
    await _openFlashcards(tester);
    repo.gradeGate = Completer<void>();
    await tester.tap(find.text('Know it'));
    await tester.tap(find.text('Know it'));
    await tester.pump();
    expect(repo.gradeCalls, 1);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Know it'))
          .onPressed,
      isNull,
    );
    expect(tester.widget<SurfaceCard>(find.byType(SurfaceCard)).onTap, isNull);
    repo.gradeGate!.complete();
    await pumpUntil(
      tester,
      () => find.text('2 / ${cards.length}').evaluate().isNotEmpty,
    );
    final rows = await pumpFuture(
      tester,
      repo.database.customSelect('SELECT repetitions FROM reviews').get(),
    );
    expect(rows, hasLength(1));
    expect(rows.single.read<int>('repetitions'), 1);
    expect(find.text(cards[1].prompt), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed flashcard save keeps the card available for retry', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    await _mountFixture(tester, repo);
    final cards = await pumpFuture(
      tester,
      repo.questions(exam: 'jlpt', level: 'N5', category: 'Vocabulary'),
    );
    await _openFlashcards(tester);
    repo.gradeGate = Completer<void>();
    repo.failNextGrade = true;
    await tester.tap(find.text('Know it'));
    repo.gradeGate!.complete();
    await pumpUntil(
      tester,
      () => find
          .text('Could not save your review. Please try again.')
          .evaluate()
          .isNotEmpty,
    );
    expect(find.text('1 / ${cards.length}'), findsOneWidget);
    expect(find.text(cards.first.prompt), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Know it'))
          .onPressed,
      isNotNull,
    );
    ScaffoldMessenger.of(tester.element(find.byType(FlashcardScreen)))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Know it'));
    await tester.pump();
    await tester.tap(find.text('Know it'));
    await pumpUntil(
      tester,
      () => find.text('2 / ${cards.length}').evaluate().isNotEmpty,
    );
    expect(repo.gradeCalls, 2);
    final rows = await pumpFuture(
      tester,
      repo.database.customSelect('SELECT repetitions FROM reviews').get(),
    );
    expect(rows.single.read<int>('repetitions'), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaving a timed load never starts a timer after disposal', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    await _mountFixture(tester, repo);
    final q = (await pumpFuture(
      tester,
      repo.questions(exam: 'jlpt', level: 'N5', limit: 1),
    )).single;
    await pumpFuture(tester, repo.saveSession(_savedSession(q, timed: true)));
    repo.bookmarkGate = Completer<void>();
    final context = tester.element(find.byType(HomeScreen));
    final router = GoRouter.of(context)..push('/session');
    await pumpUntil(tester, () => repo.bookmarkReads > 0);
    router.pop();
    await tester.pumpAndSettle();
    repo.bookmarkGate!.complete();
    await pumpUntil(tester, () => repo.bookmarkReturns > 0);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(SessionScreen), findsNothing);
    expect(tester.takeException(), isNull);
    // The widget-test binding also rejects a leaked periodic timer at teardown.
  });

  testWidgets(
    'queued answers finish saving after the session route is removed',
    (tester) async {
      final repo = _ControlledRepository();
      await _mountFixture(tester, repo);
      final cards = await pumpFuture(
        tester,
        repo.questions(exam: 'jlpt', level: 'N5', category: 'Vocabulary'),
      );
      final q = cards.firstWhere(
        (q) => q.type == 'vocabulary' && q.options.length > 1,
      );
      await pumpFuture(tester, repo.saveSession(_savedSession(q)));
      GoRouter.of(tester.element(find.byType(HomeScreen))).push('/session');
      await pumpUntil(
        tester,
        () => find.byType(QuestionRenderer).evaluate().isNotEmpty,
      );
      final beforeWrites = repo.sessionWrites;
      final beforeCommits = repo.sessionCommits;
      repo.sessionWriteGate = Completer<void>();
      tester.widget<QuestionRenderer>(find.byType(QuestionRenderer)).onChanged([
        q.options.first.id,
      ]);
      await pumpUntil(tester, () => repo.sessionWrites > beforeWrites);
      tester.widget<QuestionRenderer>(find.byType(QuestionRenderer)).onChanged([
        q.options.last.id,
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
      repo.sessionWriteGate!.complete();
      await pumpUntil(tester, () => repo.sessionCommits == beforeCommits + 2);
      final saved = (await pumpFuture(tester, repo.loadSession()))!;
      expect((saved['answers'] as Map)[q.id], [q.options.last.id]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('online mock setup uses the validated library configuration', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    await tester.runAsync(() => repo.initialize());
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final gateway = _CountingConfigGateway(repo);
    final app = AppController(repo, gateway, prefs, requireInternet: true)
      ..catalog = {
        'examConfigs': [
          {'id': 'jlpt-n5', 'sections': <Object>[]},
        ],
      };
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpFuture(tester, repo.close());
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => app)],
        child: const MaterialApp(home: MockSetupScreen()),
      ),
    );
    await pumpUntil(
      tester,
      () => find.text('Shape your session').evaluate().isNotEmpty,
    );
    expect(gateway.configRequests, 0);
    await tester.scrollUntilVisible(
      find.text('Start timed practice'),
      300,
      scrollable: pageScrollable,
    );
    await tester.pump();
    expect(find.text('Start timed practice'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Start timed practice'),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('disposed legacy mock setup stops after its remote response', (
    tester,
  ) async {
    final repo = _ControlledRepository();
    await tester.runAsync(() => repo.initialize());
    SharedPreferences.setMockInitialValues({});
    final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
    final gateway = _CountingConfigGateway(repo);
    final app = AppController(repo, gateway, prefs);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpFuture(tester, repo.close());
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => app)],
        child: const MaterialApp(home: MockSetupScreen()),
      ),
    );
    expect(gateway.configRequests, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    gateway.response.complete({});
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(repo.questionQueries, 0);
    expect(tester.takeException(), isNull);
  });
}
