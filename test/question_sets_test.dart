import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/downloads/question_sets.dart';
import 'package:michi/features/downloads/question_sets_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_test_support.dart' show pumpFuture, pumpUntil;

const _n5 = QuestionSetTrack(exam: 'jlpt', level: 'N5');

StudyQuestion _question(int index, {String level = 'N5', String? media}) =>
    StudyQuestion(
      id: 'set-${index.toString().padLeft(4, '0')}',
      exam: 'jlpt',
      level: level,
      category: 'Vocabulary',
      type: 'single',
      prompt: 'Original practice $index',
      options: const [
        QuestionOption(id: 'a', text: '一'),
        QuestionOption(id: 'b', text: '二'),
      ],
      correctAnswers: const ['a'],
      audioAsset: media,
    );

Future<StudyRepository> _repository(List<StudyQuestion> questions) async {
  final repo = StudyRepository(
    database: StudyDatabase.forTesting(NativeDatabase.memory()),
    seedStarter: false,
  );
  await repo.initialize();
  await repo.database.customStatement(
    'INSERT INTO packages(id,version,json,downloaded_at) VALUES(?,?,?,?)',
    ['set-fixture', 1, '{}', DateTime.now().toIso8601String()],
  );
  await repo.database.transaction(() async {
    for (final question in questions) {
      await repo.database.customStatement(
        'INSERT INTO questions(id,package_id,exam,level,category,field_id,type,fingerprint,json) '
        'VALUES(?,?,?,?,?,?,?,?,?)',
        [
          question.id,
          'set-fixture',
          question.exam,
          question.level,
          question.category,
          question.fieldId,
          question.type,
          question.id,
          jsonEncode(question.toJson()),
        ],
      );
    }
  });
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('32 questions produce ten distinct balanced and reproducible sets', () {
    final questions = List.generate(32, _question);
    final forward = buildQuestionSets(_n5, questions);
    final reverse = buildQuestionSets(_n5, questions.reversed.toList());
    expect(forward, hasLength(10));
    expect(forward.map((set) => set.questions.length).toSet(), {3, 4});
    final ids = forward.expand((set) => set.questionIds).toList();
    expect(ids, hasLength(32));
    expect(ids.toSet(), hasLength(32));
    expect(ids.toSet(), questions.map((question) => question.id).toSet());
    expect(
      forward.map((set) => set.fingerprint),
      reverse.map((set) => set.fingerprint),
    );
    expect(forward.map((set) => set.number), List.generate(10, (i) => i + 1));
  });

  test('small or empty tracks never show empty or invented sets', () {
    expect(buildQuestionSets(_n5, []), isEmpty);
    final sets = buildQuestionSets(_n5, List.generate(3, _question));
    expect(sets, hasLength(3));
    expect(sets.every((set) => set.questions.length == 1), isTrue);
    expect(
      () => buildQuestionSets(_n5, [_question(0)], maximumSets: 11),
      throwsArgumentError,
    );
  });

  test('sets reject duplicate questions and prevent N5/N3 mixing', () {
    expect(
      () => buildQuestionSets(_n5, [_question(0), _question(0)]),
      throwsArgumentError,
    );
    expect(
      () => buildQuestionSets(_n5, [_question(0, level: 'N3')]),
      throwsArgumentError,
    );
  });

  test(
    'library paginates beyond one query and filters to the chosen level',
    () async {
      final repo = await _repository([
        ...List.generate(501, _question),
        _question(900, level: 'N3'),
      ]);
      addTearDown(repo.close);
      SharedPreferences.setMockInitialValues({});
      final library = QuestionSetLibrary(
        repository: repo,
        preferences: await SharedPreferences.getInstance(),
        requireOnline: () async => true,
        loadMedia: (_) async {},
      );
      final sets = await library.load(_n5);
      expect(sets, hasLength(10));
      final questions = sets.expand((set) => set.questions).toList();
      expect(questions, hasLength(501));
      expect(questions.every((question) => question.level == 'N5'), isTrue);
    },
  );

  test(
    'download caches shared media once and preserves the active study',
    () async {
      final repo = await _repository([
        _question(0, media: 'assets/shared.mp3'),
        _question(1, media: 'assets/shared.mp3'),
      ]);
      addTearDown(repo.close);
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final media = <String>[];
      final library = QuestionSetLibrary(
        repository: repo,
        preferences: prefs,
        requireOnline: () async => true,
        loadMedia: (path) async {
          media.add(path);
        },
      );
      final session = {
        'id': 'keep-n3',
        'exam': 'jlpt',
        'level': 'N3',
        'answers': {
          'q': ['a'],
        },
      };
      await repo.saveSession(session);
      final set = buildQuestionSets(
        _n5,
        await repo.questions(),
        maximumSets: 1,
      ).single;
      expect(library.isDownloaded(set), isFalse);
      await library.download(set);
      expect(media, ['assets/shared.mp3']);
      expect(library.isDownloaded(set), isTrue);
      expect(await repo.loadSession(), session);
      final reopened = QuestionSetLibrary(
        repository: repo,
        preferences: prefs,
        requireOnline: () async => true,
        loadMedia: (_) async {},
      );
      expect(reopened.isDownloaded(set), isTrue);
      expect(await repo.history(), isEmpty);
    },
  );

  test('offline or broken media never marks a set as downloaded', () async {
    final repo = await _repository([_question(0, media: 'assets/missing.mp3')]);
    addTearDown(repo.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    var online = false;
    final library = QuestionSetLibrary(
      repository: repo,
      preferences: prefs,
      requireOnline: () async => online,
      loadMedia: (_) async => throw StateError('Missing media'),
    );
    final set = (await library.load(_n5)).single;
    await expectLater(library.download(set), throwsStateError);
    expect(library.isDownloaded(set), isFalse);
    online = true;
    await expectLater(library.download(set), throwsStateError);
    expect(library.isDownloaded(set), isFalse);
  });

  test(
    'changed content invalidates a download and stale sets cannot download',
    () async {
      final repo = await _repository([_question(0)]);
      addTearDown(repo.close);
      SharedPreferences.setMockInitialValues({});
      final library = QuestionSetLibrary(
        repository: repo,
        preferences: await SharedPreferences.getInstance(),
        requireOnline: () async => true,
        loadMedia: (_) async {},
      );
      final original = (await library.load(_n5)).single;
      await library.download(original);
      final changed = _question(0).toJson()
        ..['prompt'] = 'Updated original question';
      await repo.database.customStatement(
        'UPDATE questions SET json=? WHERE id=?',
        [jsonEncode(changed), _question(0).id],
      );
      final updated = (await library.load(_n5)).single;
      expect(library.isDownloaded(updated), isFalse);
      await expectLater(library.download(original), throwsStateError);
    },
  );

  testWidgets(
    'downloaded set enables Start and still explains the internet requirement',
    (tester) async {
      final repo = (await tester.runAsync(
        () => _repository(List.generate(12, _question)),
      ))!;
      SharedPreferences.setMockInitialValues({});
      final prefs = (await tester.runAsync(SharedPreferences.getInstance))!;
      final app = AppController(repo, FirebaseGateway(repo), prefs);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(repo.close);
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appProvider.overrideWith((ref) => app)],
          child: const MaterialApp(
            home: QuestionSetsScreen(track: _n5, title: 'JLPT N5'),
          ),
        ),
      );
      await pumpUntil(
        tester,
        () => find.text('Question set 1').evaluate().isNotEmpty,
      );
      expect(
        find.text(
          'Each set has different questions. Download a set, then start studying. Internet access is required.',
        ),
        findsOneWidget,
      );
      var start = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Start set').first,
      );
      expect(start.onPressed, isNull);
      await tester.tap(find.text('Download set').first);
      await pumpUntil(
        tester,
        () => find.text('Redownload').evaluate().isNotEmpty,
      );
      start = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Start set').first,
      );
      expect(start.onPressed, isNotNull);
      expect(
        prefs.getKeys().where(
          (key) => key.startsWith('michi.question-set.v1/'),
        ),
        hasLength(1),
      );
      expect(await pumpFuture(tester, repo.loadSession()), isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
