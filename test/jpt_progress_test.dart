import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/jpt/jpt_audio_controller.dart';
import 'package:michi/features/jpt/jpt_entry.dart';
import 'package:michi/features/jpt/jpt_models.dart';
import 'package:michi/features/jpt/jpt_screens.dart';

import 'support/jpt_fakes.dart';

import 'package:shared_preferences/shared_preferences.dart';

class _ConnectionApp extends AppController {
  _ConnectionApp(super.repo, super.gateway, super.prefs);
  bool connected = true;
  @override
  bool get onlineReady => connected;
  void disconnect() {
    connected = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 12, 11, 12);
  late StudyRepository study;
  late JptProgressRecorder progress;

  setUp(() {
    study = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
      clock: () => now,
    );
    progress = JptProgressRecorder(study, FakeJptRepository());
  });
  tearDown(() => study.close());

  test(
    'canonical grammar and reading preserve the legacy progress fields',
    () async {
      for (final category in ['grammar', 'reading']) {
        final base = jptQuestion('jpt-$category').toJson();
        final previous = JptQuestion.fromJson({
          ...base,
          'questionType': category,
        });
        final updated = JptQuestion.fromJson({
          ...base,
          'questionType': 'normal',
          'category': category,
          'marksPerQuestion': 2,
        });
        final previousSnapshot = await progress.snapshot(previous);
        final updatedSnapshot = await progress.snapshot(updated);
        expect(updatedSnapshot.toJson(), previousSnapshot.toJson());
        expect(updated.toJson()['marksPerQuestion'], 2);
        final shuffled = updated.shuffledOptions();
        expect(shuffled.category, category);
        expect(shuffled.marksPerQuestion, 2);
        expect(
          () => JptQuestion.fromJson({
            ...updated.toJson(),
            'marksPerQuestion': 3,
          }),
          throwsA(isA<JptValidationException>()),
        );
      }
    },
  );

  test(
    'losing the internet gate silences JPT and releases its listener',
    () async {
      SharedPreferences.setMockInitialValues({});
      final app = _ConnectionApp(
        study,
        FirebaseGateway(study),
        await SharedPreferences.getInstance(),
      );
      final backend = FakeJptAudioBackend();
      final player = NetworkBoundJptAudioController(app, backend: backend);
      await player.toggle('https://example.invalid/original.mp3');
      expect(player.phase, JptAudioPhase.playing);
      app.disconnect();
      expect(player.phase, JptAudioPhase.idle);
      expect(backend.stops, greaterThan(0));
      player.dispose();
      app.disconnect();
      await Future<void>.delayed(Duration.zero);
      expect(backend.disposals, 1);
      app.dispose();
    },
  );

  test(
    'partial answer and retry share one attempt, XP and review grade',
    () async {
      final question = jptQuestion('jpt-progress-one');
      final event = JptAnswerEvent(
        sessionId: 'jpt-session-one',
        question: question,
        selectedIndex: question.correctIndex,
        elapsed: const Duration(seconds: 8),
        answeredAt: now,
      );
      await progress.recordAnswer(event);
      await progress.recordAnswer(event);
      final stats = await study.stats();
      expect(stats.total, 1);
      expect(stats.correct, 1);
      expect(stats.xp, 10);
      expect(
        (await study.pendingSync()).where((row) => row['kind'] == 'progress'),
        hasLength(1),
      );
      final reviews = await study.database
          .customSelect('SELECT repetitions FROM reviews')
          .get();
      expect(reviews.single.read<int>('repetitions'), 1);
    },
  );

  test(
    'Nepali-only explanations still save through the existing progress store',
    () async {
      final question = JptQuestion.fromJson({
        ...jptQuestion('ne-only').toJson(),
        'explanation': {'ne': 'यो सही उत्तरको व्याख्या हो।'},
      });
      await progress.recordAnswer(
        JptAnswerEvent(
          sessionId: 'ne-progress',
          question: question,
          selectedIndex: question.correctIndex,
          elapsed: const Duration(seconds: 3),
          answeredAt: now,
        ),
      );
      final saved = (await study.questions()).single;
      expect(saved.explanation('ne'), 'यो सही उत्तरको व्याख्या हो।');
      expect(saved.explanation('en'), isNotEmpty);
      expect((await study.stats()).correct, 1);
    },
  );

  test('missing media cannot prevent an answer from being saved', () async {
    final recorder = JptProgressRecorder(
      study,
      FakeJptRepository()..failMedia = true,
    );
    final question = jptQuestion('missing-progress-media', media: true);
    await recorder.recordAnswer(
      JptAnswerEvent(
        sessionId: 'missing-media',
        question: question,
        selectedIndex: question.correctIndex,
        elapsed: const Duration(seconds: 3),
        answeredAt: now,
      ),
    );
    final saved = (await study.questions()).single;
    expect(saved.audioAsset, isNull);
    expect(saved.imageAsset, isNull);
    expect((await study.stats()).correct, 1);
  });

  test('question IDs must also fit durable progress and sync identifiers', () {
    for (final id in ['unsafe/id', 'x' * 161]) {
      expect(
        () => JptQuestion.fromJson({...jptQuestion('safe').toJson(), 'id': id}),
        throwsA(isA<JptValidationException>()),
      );
    }
  });

  test(
    'finish and repeated finish do not award existing answers twice',
    () async {
      final questions = [
        jptQuestion('jpt-finish-one'),
        jptQuestion('jpt-finish-two', number: 2),
      ];
      await progress.recordAnswer(
        JptAnswerEvent(
          sessionId: 'jpt-finish',
          question: questions[0],
          selectedIndex: questions[0].correctIndex,
          elapsed: const Duration(seconds: 4),
          answeredAt: now,
        ),
      );
      final result = JptQuizResult(
        sessionId: 'jpt-finish',
        level: 'N5',
        questions: questions,
        answers: {
          questions[0].id: questions[0].correctIndex,
          questions[1].id: (questions[1].correctIndex + 1) % 4,
        },
        startedAt: now,
        finishedAt: now.add(const Duration(seconds: 15)),
      );
      await progress.recordCompletion(result);
      await progress.recordCompletion(result);
      final stats = await study.stats();
      expect(stats.total, 2);
      expect(stats.correct, 1);
      expect(stats.xp, 14);
      expect((await study.history()), hasLength(1));
      final reviews = await study.database
          .customSelect(
            'SELECT repetitions FROM reviews WHERE question_id=\'jpt-finish-one\'',
          )
          .get();
      expect(reviews.single.read<int>('repetitions'), 1);
      expect(
        (await study.pendingSync()).where((row) => row['kind'] == 'progress'),
        hasLength(2),
      );
      expect(result.score.marksScored, 2);
      expect(result.score.totalPossible, 4);
    },
  );

  test(
    'JPT cache preserves saved legacy session and previous level questions',
    () async {
      final old = await progress.snapshot(
        jptQuestion('old-level', level: 'N4'),
      );
      await study.cacheJptQuestions([old]);
      final session = <String, dynamic>{
        'id': 'legacy-saved',
        'exam': 'jlpt',
        'questionIds': ['unchanged-question'],
        'answers': {
          'unchanged-question': ['b'],
        },
        'index': 3,
      };
      await study.saveSession(session);
      await study.cacheJptQuestions([
        await progress.snapshot(jptQuestion('new-level')),
      ]);
      expect(await study.loadSession(), session);
      expect(
        (await study.questions(exam: 'jpt', level: 'N4')).single.id,
        old.id,
      );
      expect(
        (await study.questions(exam: 'jpt', level: 'N5')).single.id,
        'new-level',
      );
    },
  );

  test(
    'cache collision rolls back new rows and retains existing question',
    () async {
      await study.cacheJptQuestions([
        await progress.snapshot(jptQuestion('shared-id', level: 'N4')),
      ]);
      await expectLater(
        study.cacheJptQuestions([
          await progress.snapshot(jptQuestion('new-before-conflict')),
          await progress.snapshot(jptQuestion('shared-id', number: 2)),
        ]),
        throwsStateError,
      );
      expect(await study.questions(exam: 'jpt', level: 'N5'), isEmpty);
      expect(
        (await study.questions(exam: 'jpt', level: 'N4')).single.id,
        'shared-id',
      );
    },
  );

  test('an existing answer cannot be overwritten through a retry', () async {
    final question = await progress.snapshot(jptQuestion('locked-answer'));
    await study.cacheJptQuestions([question]);
    await study.recordAttempt(question, ['2'], attemptId: 'locked-attempt');
    await expectLater(
      study.recordAttempt(question, ['1'], attemptId: 'locked-attempt'),
      throwsStateError,
    );
    expect((await study.stats()).correct, 1);
    expect((await study.stats()).total, 1);
  });

  test(
    'N4 wrong answer contributes zero marks and persists its mistake',
    () async {
      final question = jptQuestion('n4-wrong', level: 'N4');
      final event = JptAnswerEvent(
        sessionId: 'jpt-n4',
        question: question,
        selectedIndex: 0,
        elapsed: const Duration(seconds: 2),
        answeredAt: now,
      );
      expect(event.marks, 0);
      await progress.recordAnswer(event);
      expect((await study.stats()).correct, 0);
      expect(
        (await study.questions(mistakesOnly: true)).single.id,
        question.id,
      );
    },
  );
}
