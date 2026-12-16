import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/content_bank.dart';
import 'package:michi/core/database/study_database.dart';
import 'package:michi/core/firebase/firebase_gateway.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/exam_bank/exam_bank_quiz.dart';
import 'package:michi/features/exam_bank/exam_bank_screen.dart';
import 'package:michi/features/jpt/jpt_audio_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/guest_test_support.dart' show pumpFuture, pumpUntil;
import 'support/jpt_fakes.dart' show FakeJptAudioBackend;

const _vocabSection = ValueKey('bank-section-vocabulary');
const _listeningSection = ValueKey('bank-section-listening');
const _audioButton = ValueKey('bank-audio');

StudyQuestion _example(String id, {bool listening = false}) => StudyQuestion(
  id: id,
  exam: 'jlpt',
  level: 'N5',
  category: listening ? 'Listening' : 'Vocabulary',
  type: listening ? 'audio' : 'single',
  prompt: 'Test prompt $id',
  correctAnswers: const ['answer'],
  audioAsset: listening ? 'content/jlpt/n5/audio/example.mp3' : null,
  explanations: const {
    'en': 'This is the sample explanation.',
    'ja': 'これは解説の例です。',
  },
  options: listening
      ? const [
          QuestionOption(id: 'wrong', text: '朝です。\nIt is morning.'),
          QuestionOption(id: 'answer', text: '夜です。\nIt is night.'),
          QuestionOption(id: 'third', text: '雨です。\nIt is raining.'),
          QuestionOption(id: 'fourth', text: '雪です。\nIt is snowing.'),
        ]
      : const [
          QuestionOption(id: 'wrong', text: 'First sample'),
          QuestionOption(id: 'answer', text: 'Second sample'),
          QuestionOption(id: 'third', text: 'Third sample'),
          QuestionOption(id: 'fourth', text: 'Fourth sample'),
        ],
);

class _FakeBank implements QuestionBank {
  _FakeBank(this.repo);

  final StudyRepository repo;
  final saved = <BankSection>{};
  Completer<void>? downloadGate;
  final _examples = {
    BankSection.vocabulary: [_example('fake-first'), _example('fake-second')],
    BankSection.listening: [_example('fake-listening', listening: true)],
  };

  @override
  Future<BankSectionStatus> status(
    BankCourse course,
    BankSection section,
  ) async => BankSectionStatus(
    count: _examples[section]?.length ?? 0,
    downloaded: saved.contains(section),
  );

  @override
  Future<void> download(BankCourse course, BankSection section) async {
    await downloadGate?.future;
    saved.add(section);
  }

  @override
  Future<List<StudyQuestion>> questions(
    BankCourse course,
    BankSection section,
  ) async {
    final questions = _examples[section] ?? const <StudyQuestion>[];
    if (questions.isEmpty) return questions;
    await repo.saveBundledSection(
      PackageManifest(
        id: 'bundled-test-${section.name}',
        title: section.title,
        exam: course.exam,
        level: course.level,
        category: section.title,
        version: 1,
        filePath: 'content/test/${section.name}.json',
        fileSize: 0,
        checksum: '',
        questionCount: questions.length,
      ),
      questions,
      downloaded: false,
    );
    return questions;
  }
}

Future<(StudyRepository, _FakeBank)> _mount(
  WidgetTester tester, {
  FakeJptAudioBackend? audio,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(440, 1050);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final (repo, app) = (await tester.runAsync(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = StudyRepository(
      database: StudyDatabase.forTesting(NativeDatabase.memory()),
      seedStarter: false,
    );
    await repo.initialize();
    return (repo, AppController(repo, FirebaseGateway(repo), prefs));
  }))!;
  final bank = _FakeBank(repo);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pumpFuture(tester, repo.close());
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appProvider.overrideWith((ref) => app),
        questionBankProvider.overrideWithValue(bank),
        if (audio != null)
          examBankAudioFactoryProvider.overrideWithValue(
            () => JptAudioController(backend: audio),
          ),
      ],
      child: MaterialApp(
        theme: michiTheme(Brightness.light),
        home: const ExamBankSectionsScreen(course: BankCourse.n5),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, bank);
}

Finder _choice(String id) => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('bank-choice-') &&
      (widget.key! as ValueKey<String>).value.endsWith('-$id'),
);

Future<void> _open(WidgetTester tester, Key section) async {
  await tester.tap(find.byKey(section));
  await pumpUntil(
    tester,
    () => find.byType(ExamBankQuizScreen).evaluate().isNotEmpty,
  );
  await tester.pumpAndSettle();
}

Future<void> _answer(WidgetTester tester, String option) async {
  await tester.tap(_choice(option));
  await pumpUntil(tester, () {
    final next = find.byKey(const ValueKey('bank-next')).evaluate();
    final finish = find.byKey(const ValueKey('bank-finish')).evaluate();
    return [
      ...next,
      ...finish,
    ].any((element) => (element.widget as FilledButton).onPressed != null);
  });
}

void main() {
  testWidgets(
    'background time is excluded from quiz duration and study minutes',
    (tester) async {
      final (repo, _) = await _mount(tester);
      await _open(tester, _vocabSection);
      final elapsed = Stopwatch()..start();
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      final paused = Stopwatch()..start();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2200)),
      );
      paused.stop();
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await _answer(tester, 'answer');
      await tester.tap(find.byKey(const ValueKey('bank-finish-early')));
      await pumpUntil(
        tester,
        () => find.text('Play again').evaluate().isNotEmpty,
      );
      final stats = await pumpFuture(tester, repo.stats());
      elapsed.stop();
      final foregroundBound = (elapsed.elapsed - paused.elapsed).inSeconds + 1;
      expect(
        stats.history.single.durationSeconds,
        lessThanOrEqualTo(foregroundBound),
      );
      expect(stats.total, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('sections show counts and track an in-flight download', (
    tester,
  ) async {
    final (_, bank) = await _mount(tester);
    expect(find.text('Vocabulary'), findsOneWidget);
    expect(find.text('Kanji'), findsOneWidget);
    expect(find.text('Listening'), findsOneWidget);
    expect(find.text('2 questions'), findsOneWidget);
    expect(find.text('1 question'), findsOneWidget);
    expect(find.text('Unavailable'), findsOneWidget);
    expect(
      tester
          .widget<ListTile>(find.byKey(const ValueKey('bank-section-kanji')))
          .onTap,
      isNull,
    );

    bank.downloadGate = Completer<void>();
    final download = find.byKey(const ValueKey('bank-download-vocabulary'));
    await tester.tap(download);
    await tester.pump();
    expect(find.text('Downloading…'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(download).onPressed, isNull);
    bank.downloadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Downloaded'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(download).onPressed, isNull);
  });

  testWidgets(
    'shuffled options lock and grade; Next and Finish save one result',
    (tester) async {
      final (repo, _) = await _mount(tester);
      await _open(tester, _vocabSection);
      final rows = [
        for (final label in ['A', 'B', 'C', 'D'])
          tester.getTopLeft(find.text(label)).dy,
      ];
      expect(rows, orderedEquals(rows.toList()..sort()));
      expect(find.text('QUESTION 1 OF 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('bank-next')), findsNothing);

      await _answer(tester, 'answer');
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.text('これは解説の例です。'), findsOneWidget);
      await tester.tap(_choice('wrong'));
      await tester.pump();
      expect(find.byIcon(Icons.cancel), findsNothing);
      expect(find.text('第1問／全2問'), findsOneWidget);
      await tester.tap(find.text('次へ'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 2 OF 2'), findsOneWidget);

      await _answer(tester, 'wrong');
      expect(
        find.descendant(
          of: _choice('wrong'),
          matching: find.byIcon(Icons.cancel),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _choice('answer'),
          matching: find.byIcon(Icons.check_circle),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('終了'));
      await pumpUntil(tester, () => find.text('50%').evaluate().isNotEmpty);
      expect(find.text('1 / 2'), findsOneWidget);
      expect(find.text('JLPT N5 · Vocabulary'), findsOneWidget);
      expect(find.text('Play again'), findsOneWidget);
      final stats = await pumpFuture(tester, repo.stats());
      expect(stats.total, 2);
      expect(stats.correct, 1);
      expect(stats.history, hasLength(1));
      await tester.tap(find.text('Back to sections'));
      await tester.pumpAndSettle();
      expect(find.byType(ExamBankSectionsScreen), findsOneWidget);
    },
  );

  testWidgets('bilingual choices remain visible during load, error and retry', (
    tester,
  ) async {
    final audio = FakeJptAudioBackend()
      ..loadGate = Completer<void>()
      ..failLoad = true;
    await _mount(tester, audio: audio);
    await _open(tester, _listeningSection);
    expect(find.text('夜です。'), findsOneWidget);
    expect(find.text('It is night.'), findsOneWidget);
    expect(find.text('朝です。'), findsOneWidget);
    expect(find.text('It is morning.'), findsOneWidget);
    await tester.tap(find.byKey(_audioButton));
    await tester.pump();
    expect(find.text('Loading audio…'), findsOneWidget);
    expect(find.text('It is night.'), findsOneWidget);
    audio.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Audio could not be played.'), findsOneWidget);

    audio.failLoad = false;
    await tester.tap(find.byKey(_audioButton));
    await tester.pumpAndSettle();
    expect(find.text('Pause'), findsOneWidget);
    expect(audio.loadedUrls.last, 'asset:///content/jlpt/n5/audio/example.mp3');
    await tester.tap(find.byKey(_audioButton));
    await tester.pumpAndSettle();
    expect(find.text('Resume'), findsOneWidget);
    await tester.tap(find.byKey(_audioButton));
    await tester.pumpAndSettle();
    expect(audio.plays, 2);
    expect(audio.loadedUrls, hasLength(2));
    final stops = audio.stops;
    await _answer(tester, 'answer');
    expect(audio.stops, greaterThan(stops));
    expect(
      tester.widget<IconButton>(find.byKey(_audioButton)).onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('戻る'));
    await tester.pumpAndSettle();
    expect(audio.disposals, 1);
  });
}
