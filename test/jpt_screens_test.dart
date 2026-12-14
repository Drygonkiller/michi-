import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/jpt/jpt_audio_controller.dart';
import 'package:michi/features/jpt/jpt_models.dart';
import 'package:michi/features/jpt/jpt_screens.dart';

import 'support/jpt_fakes.dart';

Future<void> renderJpt(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(theme: michiTheme(Brightness.light), home: screen),
  );
  await tester.pumpAndSettle();
}

Widget fakeImage(BuildContext context, String url) => const SizedBox(
  key: ValueKey('test-network-image'),
  width: double.infinity,
  height: 160,
  child: ColoredBox(color: Colors.blue),
);

void main() {
  testWidgets('changing course stops JPT audio without submitting the quiz', (
    tester,
  ) async {
    final backend = FakeJptAudioBackend();
    final controller = JptAudioController(backend: backend);
    var changed = false, completed = false;
    await renderJpt(
      tester,
      JptQuizScreen(
        repository: FakeJptRepository(
          questions: [jptQuestion('switch', media: true)],
        ),
        level: 'N5',
        imageBuilder: fakeImage,
        audioFactory: () => controller,
        onComplete: (_) async {
          completed = true;
        },
        onChangeCourse: (context, fromQuiz) async {
          expect(fromQuiz, isTrue);
          expect(controller.phase, JptAudioPhase.idle);
          changed = true;
        },
      ),
    );
    await tester.tap(find.text('Play audio'));
    await tester.pumpAndSettle();
    expect(controller.phase, JptAudioPhase.playing);
    final stops = backend.stops;
    await tester.tap(find.byKey(const ValueKey('jpt-change-course')));
    await tester.pumpAndSettle();
    expect(changed, isTrue);
    expect(completed, isFalse);
    expect(backend.stops, greaterThan(stops));
  });

  testWidgets('course change waits until the current JPT answer is saved', (
    tester,
  ) async {
    final save = Completer<void>();
    var changes = 0;
    await renderJpt(
      tester,
      JptQuizScreen(
        repository: FakeJptRepository(questions: [jptQuestion('saving')]),
        level: 'N5',
        audioFactory: () => JptAudioController(backend: FakeJptAudioBackend()),
        onAnswer: (_) => save.future,
        onChangeCourse: (_, _) async {
          changes++;
        },
      ),
    );
    await tester.tap(find.text('saving answer 2'));
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('jpt-change-course')))
          .onPressed,
      isNull,
    );
    expect(changes, 0);
    save.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('jpt-change-course')));
    await tester.pumpAndSettle();
    expect(changes, 1);
  });

  testWidgets('N1–N5 stay ordered and Coming soon cannot open an empty quiz', (
    tester,
  ) async {
    final repository = FakeJptRepository(levels: jptLevels().reversed.toList());
    await renderJpt(
      tester,
      JptLevelsScreen(
        repository: repository,
        audioFactory: () => JptAudioController(backend: FakeJptAudioBackend()),
      ),
    );
    final tops = [
      for (var n = 1; n <= 5; n++)
        tester.getTopLeft(find.byKey(ValueKey('jpt-level-N$n'))).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    expect(find.text('Coming soon'), findsNWidgets(3));
    expect(find.text('3 marks per question'), findsOneWidget);
    expect(find.text('2 marks per question'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('jpt-level-N1')));
    await tester.pumpAndSettle();
    expect(find.text('N1: Coming soon'), findsOneWidget);
    expect(find.byType(JptQuizScreen), findsNothing);
    expect(repository.questionLoads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'correct shuffled option locks once and records its canonical index',
    (tester) async {
      final q = jptQuestion('canonical', correctIndex: 2);
      final events = <JptAnswerEvent>[];
      final results = <JptQuizResult>[];
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(questions: [q]),
          level: 'N5',
          random: Random(17),
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
          onAnswer: (event) async {
            events.add(event);
          },
          onComplete: (result) async {
            results.add(result);
          },
        ),
      );
      expect(find.byKey(const ValueKey('jpt-next')), findsNothing);
      await tester.tap(find.text('canonical answer 2'));
      await tester.pumpAndSettle();
      expect(events, hasLength(1));
      expect(events.single.selectedIndex, 2);
      expect(identical(events.single.question, q), isTrue);
      expect(events.single.correct, isTrue);
      expect(events.single.marks, 2);
      expect(find.text('2 marks'), findsOneWidget);
      expect(find.byKey(const ValueKey('jpt-correct-option')), findsOneWidget);
      expect(find.byKey(const ValueKey('jpt-wrong-option')), findsNothing);
      expect(find.text('Explanation for canonical.'), findsOneWidget);
      for (var row = 0; row < 4; row++) {
        final button = tester.widget<OutlinedButton>(
          find.byKey(ValueKey('jpt-option-$row')),
        );
        expect(button.onPressed, isNull);
      }
      await tester.tap(find.text('canonical answer 0'), warnIfMissed: false);
      await tester.pump();
      expect(events, hasLength(1));
      await tester.tap(find.byKey(const ValueKey('jpt-next')));
      await tester.pumpAndSettle();
      expect(results, hasLength(1));
      expect(results.single.questionIds, ['canonical']);
      expect(results.single.answers, {'canonical': 2});
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text('1 / 1 correct'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wrong N4 answer marks both choices and gives zero out of three',
    (tester) async {
      final events = <JptAnswerEvent>[];
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(
            questions: [jptQuestion('n4', level: 'N4', correctIndex: 0)],
          ),
          level: 'N4',
          random: Random(4),
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
          onAnswer: (event) async {
            events.add(event);
          },
        ),
      );
      await tester.tap(find.text('n4 answer 1'));
      await tester.pumpAndSettle();
      expect(events.single.correct, isFalse);
      expect(events.single.marks, 0);
      expect(find.byKey(const ValueKey('jpt-wrong-option')), findsOneWidget);
      expect(find.byKey(const ValueKey('jpt-correct-option')), findsOneWidget);
      expect(find.text('0 marks'), findsOneWidget);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('0 / 3'), findsOneWidget);
      expect(find.text('0 / 1 correct'), findsOneWidget);
    },
  );

  testWidgets(
    'Next, Finish and Play again preserve marks and create a fresh run',
    (tester) async {
      final repository = FakeJptRepository(
        questions: [jptQuestion('first'), jptQuestion('second', number: 2)],
      );
      final events = <JptAnswerEvent>[];
      final results = <JptQuizResult>[];
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: repository,
          level: 'N5',
          random: Random(8),
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
          onAnswer: (event) async {
            events.add(event);
          },
          onComplete: (result) async {
            results.add(result);
          },
        ),
      );
      for (var index = 0; index < 2; index++) {
        final id = find.text('first answer 2').evaluate().isNotEmpty
            ? 'first'
            : 'second';
        expect(find.text('Question ${index + 1}/2'), findsOneWidget);
        await tester.tap(find.text('$id answer 2'));
        await tester.pumpAndSettle();
        expect(find.text(index == 0 ? 'Next' : 'Finish'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('jpt-next')));
        await tester.pumpAndSettle();
      }
      expect(find.text('4 / 4'), findsOneWidget);
      expect(results.single.score.marksScored, 4);
      expect(events.map((event) => event.question.id).toSet(), hasLength(2));
      final oldSession = results.single.sessionId;
      await tester.tap(find.byKey(const ValueKey('jpt-play-again')));
      await tester.pumpAndSettle();
      expect(repository.questionLoads, 2);
      expect(find.text('Question 1/2'), findsOneWidget);
      expect(find.text('0 marks'), findsOneWidget);
      final id = find.text('first answer 2').evaluate().isNotEmpty
          ? 'first'
          : 'second';
      await tester.tap(find.text('$id answer 2'));
      await tester.pumpAndSettle();
      expect(events.last.sessionId, isNot(oldSession));
    },
  );

  testWidgets(
    'media appears image then audio then options; audio pauses and stops on answer',
    (tester) async {
      final backend = FakeJptAudioBackend();
      final controller = JptAudioController(backend: backend);
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(
            questions: [jptQuestion('media', media: true)],
          ),
          level: 'N5',
          imageBuilder: fakeImage,
          audioFactory: () => controller,
        ),
      );
      final imageTop = tester
          .getTopLeft(find.byKey(const ValueKey('test-network-image')))
          .dy;
      final audioTop = tester
          .getTopLeft(find.byKey(const ValueKey('jpt-audio-toggle')))
          .dy;
      final optionsTop = tester
          .getTopLeft(find.byKey(const ValueKey('jpt-options')))
          .dy;
      expect(imageTop, lessThan(audioTop));
      expect(audioTop, lessThan(optionsTop));
      for (var index = 0; index < 4; index++) {
        expect(find.text('media answer $index'), findsOneWidget);
      }
      expect(backend.plays, 0);
      await tester.tap(find.text('Play audio'));
      await tester.pumpAndSettle();
      expect(controller.phase, JptAudioPhase.playing);
      await tester.tap(find.text('Pause audio'));
      await tester.pumpAndSettle();
      expect(controller.phase, JptAudioPhase.paused);
      await tester.tap(find.text('Resume audio'));
      await tester.pumpAndSettle();
      expect(controller.phase, JptAudioPhase.playing);
      expect(backend.loadedUrls, hasLength(1));
      expect(backend.rewinds, 0);
      final beforeAnswer = backend.stops;
      await tester.tap(find.text('media answer 2'));
      await tester.pumpAndSettle();
      expect(controller.phase, JptAudioPhase.idle);
      expect(backend.stops, greaterThan(beforeAnswer));
      final beforeFinish = backend.stops;
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(backend.stops, greaterThan(beforeFinish));
      expect(find.text('2 / 2'), findsOneWidget);
    },
  );

  testWidgets(
    'leaving or backgrounding a quiz stops and disposes its single player',
    (tester) async {
      final backend = FakeJptAudioBackend();
      final controller = JptAudioController(backend: backend);
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(
            questions: [jptQuestion('leave', media: true)],
          ),
          level: 'N5',
          imageBuilder: fakeImage,
          audioFactory: () => controller,
        ),
      );
      await tester.tap(find.text('Play audio'));
      await tester.pumpAndSettle();
      expect(controller.phase, JptAudioPhase.playing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(controller.phase, JptAudioPhase.idle);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.tap(find.text('Play audio'));
      await tester.pumpAndSettle();
      final beforeLeave = backend.stops;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(backend.stops, greaterThan(beforeLeave));
      expect(backend.disposals, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'offline levels and questions can retry without an empty quiz crash',
    (tester) async {
      final repository = FakeJptRepository()..failLevels = true;
      await renderJpt(
        tester,
        JptLevelsScreen(
          repository: repository,
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
        ),
      );
      expect(
        find.textContaining('Check your internet connection'),
        findsOneWidget,
      );
      repository.failLevels = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(repository.levelLoads, 2);
      repository.failQuestions = true;
      await tester.tap(find.byKey(const ValueKey('jpt-level-N5')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Check your internet connection'),
        findsOneWidget,
      );
      repository.failQuestions = false;
      repository.questions = [];
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Questions are coming soon.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'missing image and audio leave all options available with retry',
    (tester) async {
      final repository = FakeJptRepository(
        questions: [jptQuestion('missing', media: true)],
      )..failMedia = true;
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: repository,
          level: 'N5',
          imageBuilder: fakeImage,
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
        ),
      );
      expect(
        find.text('Image unavailable. You can still answer.'),
        findsOneWidget,
      );
      expect(
        find.text('Audio unavailable. You can still answer.'),
        findsOneWidget,
      );
      for (var row = 0; row < 4; row++) {
        expect(
          tester
              .widget<OutlinedButton>(find.byKey(ValueKey('jpt-option-$row')))
              .onPressed,
          isNotNull,
        );
      }
      repository.failMedia = false;
      await tester.tap(find.text('Retry').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('test-network-image')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('broken audio reports its error without hiding answers', (
    tester,
  ) async {
    final backend = FakeJptAudioBackend()..failLoad = true;
    await renderJpt(
      tester,
      JptQuizScreen(
        repository: FakeJptRepository(
          questions: [jptQuestion('broken', media: true)],
        ),
        level: 'N5',
        imageBuilder: fakeImage,
        audioFactory: () => JptAudioController(backend: backend),
      ),
    );
    await tester.tap(find.text('Play audio'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('jpt-audio-error')), findsOneWidget);
    expect(find.text('Retry audio'), findsOneWidget);
    expect(find.text('broken answer 2'), findsOneWidget);
    backend.failLoad = false;
    await tester.tap(find.text('Retry audio'));
    await tester.pumpAndSettle();
    expect(find.text('Pause audio'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'failed progress recording stays visible and retries the same answer event',
    (tester) async {
      final events = <JptAnswerEvent>[];
      var fail = true;
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(),
          level: 'N5',
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
          onAnswer: (event) async {
            events.add(event);
            if (fail) throw StateError('Disk temporarily unavailable');
          },
        ),
      );
      await tester.tap(find.text('one answer 2'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('jpt-save-error')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const ValueKey('jpt-next')))
            .onPressed,
        isNull,
      );
      expect(events, hasLength(1));
      fail = false;
      await tester.tap(find.byKey(const ValueKey('jpt-save-retry')));
      await tester.pumpAndSettle();
      expect(events, hasLength(2));
      expect(identical(events.first, events.last), isTrue);
      expect(find.byKey(const ValueKey('jpt-save-error')), findsNothing);
      expect(find.text('2 marks'), findsOneWidget);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
    },
  );

  testWidgets(
    'the explanation language can differ from the interface language',
    (tester) async {
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(),
          level: 'N5',
          languageCode: 'en',
          explanationLanguageCode: 'ne',
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
        ),
      );
      await tester.tap(find.text('one answer 2'));
      await tester.pumpAndSettle();
      expect(find.text('one को व्याख्या।'), findsOneWidget);
      expect(find.text('Finish'), findsOneWidget);
      expect(find.text('Explanation'), findsOneWidget);
    },
  );

  testWidgets('future active levels use marks supplied by level metadata', (
    tester,
  ) async {
    final levels = jptLevels();
    levels[2] = const JptLevel(
      level: 'N3',
      title: 'JPT N3',
      order: 3,
      marksPerQuestion: 5,
      questionCount: 1,
      isComingSoon: false,
    );
    final events = <JptAnswerEvent>[];
    await renderJpt(
      tester,
      JptLevelsScreen(
        repository: FakeJptRepository(
          levels: levels,
          questions: [jptQuestion('future', level: 'N3')],
        ),
        onAnswer: (event) async {
          events.add(event);
        },
        audioFactory: () => JptAudioController(backend: FakeJptAudioBackend()),
      ),
    );
    expect(find.text('5 marks per question'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('jpt-level-N3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('future answer 2'));
    await tester.pumpAndSettle();
    expect(events.single.marks, 5);
    expect(find.text('5 marks'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('5 / 5'), findsOneWidget);
  });

  testWidgets(
    'Nepali labels and explanations preserve the Japanese question content',
    (tester) async {
      final q = JptQuestion(
        id: 'nepali',
        level: 'N5',
        hasStar: true,
        sourceTest: 'original-nepali',
        sourceQuestionNo: 1,
        promptText: '正しい答えを選んでください。',
        options: const ['いち', 'に', 'さん', 'よん'],
        correctIndex: 1,
        explanation: const {'en': 'Two.', 'ne': 'यसको अर्थ दुई हो।'},
      );
      await renderJpt(
        tester,
        JptQuizScreen(
          repository: FakeJptRepository(questions: [q]),
          level: 'N5',
          languageCode: 'ne',
          audioFactory: () =>
              JptAudioController(backend: FakeJptAudioBackend()),
        ),
      );
      expect(find.text('प्रश्न 1/1'), findsOneWidget);
      expect(find.text('正しい答えを選んでください。'), findsOneWidget);
      expect(find.byKey(const ValueKey('jpt-audio-toggle')), findsNothing);
      await tester.tap(find.text('に'));
      await tester.pumpAndSettle();
      expect(find.text('यसको अर्थ दुई हो।'), findsOneWidget);
      expect(find.text('समाप्त गर्नुहोस्'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
