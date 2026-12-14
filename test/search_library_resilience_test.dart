import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/downloads/online_library_screen.dart';
import 'package:michi/features/learn/learn_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_test_support.dart' show pumpFuture, pumpUntil, tapText;

class _SearchRequest {
  _SearchRequest(this.query);
  final String? query;
  final result = Completer<List<StudyQuestion>>();
}

class _Repository extends StudyRepository {
  _Repository()
    : super(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );

  final searches = <_SearchRequest>[];
  final aggregates = <Completer<List<StudyTrackCount>>>[];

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
    final request = _SearchRequest(search);
    searches.add(request);
    return request.result.future;
  }

  @override
  Future<List<StudyTrackCount>> studyTrackCounts() {
    final request = Completer<List<StudyTrackCount>>();
    aggregates.add(request);
    return request.future;
  }
}

StudyQuestion _question(String prompt) => StudyQuestion(
  id: prompt,
  exam: 'jlpt',
  level: 'N5',
  category: 'Vocabulary',
  type: 'single',
  prompt: prompt,
  options: const [
    QuestionOption(id: 'one', text: '一'),
    QuestionOption(id: 'two', text: '二'),
  ],
  correctAnswers: const ['one'],
);

List<StudyTrackCount> _tracks({int n5 = 32}) => [
  (exam: 'jlpt', level: 'N5', fieldId: '', count: n5),
  (exam: 'jpt', level: '', fieldId: '', count: 42),
  (exam: 'ssw', level: '', fieldId: 'food-service', count: 26),
];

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

Future<AppController> _mount(
  WidgetTester tester,
  _Repository repo,
  Widget screen,
) async {
  await tester.runAsync(_loadFonts);
  SharedPreferences.setMockInitialValues({'language': 'en'});
  final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
  final app = AppController(repo, FirebaseGateway(repo), prefs)
    ..onlineLibraryRevision = 1
    ..onlineQuestionCount = 300;
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(repo.close);
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appProvider.overrideWith((ref) => app)],
      child: Consumer(
        builder: (context, ref, child) {
          final controller = ref.watch(appProvider);
          return MaterialApp(
            locale: Locale(controller.language),
            supportedLocales: const [Locale('en'), Locale('ne')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: michiTheme(Brightness.light),
            home: screen,
          );
        },
      ),
    ),
  );
  await tester.pump();
  return app;
}

Future<void> _query(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(const Duration(milliseconds: 300));
}

Finder _trackCount(String label, String count) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(ListTile)),
  matching: find.text(count),
);

void main() {
  testWidgets('failed search stops loading and Retry can return results', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, const SearchScreen());
    await _query(tester, '  neko  ');
    expect(repo.searches.single.query, 'neko');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    repo.searches.single.result.completeError(StateError('Search read failed'));
    await pumpUntil(
      tester,
      () => find.text('Search unavailable').evaluate().isNotEmpty,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tapText(tester, 'Retry');
    await tester.pump(const Duration(milliseconds: 300));
    expect(repo.searches, hasLength(2));
    expect(repo.searches.last.query, 'neko');
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    repo.searches.last.result.complete([_question('Recovered search result')]);
    await pumpUntil(
      tester,
      () => find.text('Recovered search result').evaluate().isNotEmpty,
    );
    expect(find.text('Search unavailable'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'clearing a query avoids a full-bank query and ignores old results',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, repo, const SearchScreen());
      await _query(tester, 'old query');
      expect(repo.searches, hasLength(1));
      await _query(tester, '   ');
      expect(repo.searches, hasLength(1));
      expect(find.text('Find your next discovery'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      repo.searches.single.result.complete([_question('Obsolete result')]);
      await tester.pump();
      await _query(tester, '');
      expect(repo.searches, hasLength(1));
      expect(find.text('Obsolete result'), findsNothing);
      expect(find.text('Find your next discovery'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an older response cannot replace a newer search result', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, const SearchScreen());
    await _query(tester, 'older');
    await _query(tester, 'newer');
    expect(repo.searches, hasLength(2));
    repo.searches.last.result.complete([_question('New result')]);
    await pumpUntil(
      tester,
      () => find.text('New result').evaluate().isNotEmpty,
    );
    repo.searches.first.result.complete([_question('Old result')]);
    await tester.pump();
    expect(find.text('New result'), findsOneWidget);
    expect(find.text('Old result'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a pending search failure after disposal causes no error', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, const SearchScreen());
    await _query(tester, 'pending');
    expect(repo.searches, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
    repo.searches.single.result.completeError(
      StateError('Late search failure'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the library renders typed track counts without loading questions',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, repo, const OnlineLibraryScreen());
      expect(repo.aggregates, hasLength(1));
      expect(repo.searches, isEmpty);
      repo.aggregates.single.complete(_tracks());
      await pumpUntil(tester, () => find.text('JLPT N5').evaluate().isNotEmpty);
      expect(_trackCount('JLPT N5', '32'), findsOneWidget);
      expect(_trackCount('JPT', '42'), findsOneWidget);
      expect(_trackCount('SSW · food-service', '26'), findsOneWidget);
      expect(repo.searches, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('language and stats notifications reuse the library aggregate', (
    tester,
  ) async {
    final repo = _Repository();
    final app = await _mount(tester, repo, const OnlineLibraryScreen());
    repo.aggregates.single.complete(_tracks());
    await pumpUntil(tester, () => find.text('JLPT N5').evaluate().isNotEmpty);
    await pumpFuture(tester, app.set('language', 'ne'));
    await tester.pumpAndSettle();
    app.notifyListeners();
    await tester.pumpAndSettle();
    expect(repo.aggregates, hasLength(1));
    expect(repo.searches, isEmpty);
    expect(_trackCount('JLPT N5', '32'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'revision and question-count changes each refresh aggregates once',
    (tester) async {
      final repo = _Repository();
      final app = await _mount(tester, repo, const OnlineLibraryScreen());
      repo.aggregates.single.complete(_tracks());
      await pumpUntil(tester, () => find.text('JLPT N5').evaluate().isNotEmpty);
      app.onlineLibraryRevision = 2;
      app.notifyListeners();
      await tester.pump();
      app.notifyListeners();
      await tester.pump();
      expect(repo.aggregates, hasLength(2));
      repo.aggregates.last.complete(_tracks(n5: 33));
      await pumpUntil(
        tester,
        () => _trackCount('JLPT N5', '33').evaluate().isNotEmpty,
      );
      app.onlineQuestionCount = 301;
      app.notifyListeners();
      await tester.pump();
      app.notifyListeners();
      await tester.pump();
      expect(repo.aggregates, hasLength(3));
      repo.aggregates.last.complete(_tracks(n5: 34));
      await pumpUntil(
        tester,
        () => _trackCount('JLPT N5', '34').evaluate().isNotEmpty,
      );
      expect(repo.searches, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed library counts show Retry and recover on the next read', (
    tester,
  ) async {
    final repo = _Repository();
    await _mount(tester, repo, const OnlineLibraryScreen());
    repo.aggregates.single.completeError(StateError('Aggregate read failed'));
    await pumpUntil(
      tester,
      () =>
          find.text('Study tracks could not be loaded.').evaluate().isNotEmpty,
    );
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tapText(tester, 'Retry');
    expect(repo.aggregates, hasLength(2));
    repo.aggregates.last.complete(_tracks());
    await pumpUntil(tester, () => find.text('JLPT N5').evaluate().isNotEmpty);
    expect(find.text('Study tracks could not be loaded.'), findsNothing);
    expect(_trackCount('JLPT N5', '32'), findsOneWidget);
    expect(repo.searches, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test(
    'track aggregates use indexed columns without decoding question JSON',
    () async {
      final repo = StudyRepository(
        database: StudyDatabase.forTesting(NativeDatabase.memory()),
        seedStarter: false,
      );
      try {
        await repo.initialize();
        await repo.database.customStatement(
          'INSERT INTO packages(id,version,json,downloaded_at) VALUES(?,?,?,?)',
          ['count-fixture', 1, '{}', '2026-11-02T00:00:00Z'],
        );
        for (final row in [
          ('one', 'jlpt', 'N5', ''),
          ('two', 'jlpt', 'N5', ''),
          ('three', 'ssw', '', 'food-service'),
        ]) {
          await repo.database.customStatement(
            'INSERT INTO questions(id,package_id,exam,level,category,field_id,type,fingerprint,json) '
            'VALUES(?,?,?,?,?,?,?,?,?)',
            [
              row.$1,
              'count-fixture',
              row.$2,
              row.$3,
              'Vocabulary',
              row.$4,
              'single',
              row.$1,
              'JSON must not be decoded by a count query',
            ],
          );
        }
        expect(await repo.studyTrackCounts(), [
          (exam: 'jlpt', level: 'N5', fieldId: '', count: 2),
          (exam: 'ssw', level: '', fieldId: 'food-service', count: 1),
        ]);
      } finally {
        await repo.close();
      }
    },
  );
}
