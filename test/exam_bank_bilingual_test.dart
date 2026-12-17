import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/app_controller.dart';
import 'package:michi/core/content_bank.dart';
import 'package:michi/core/models.dart';
import 'package:michi/shared/widgets.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/exam_bank/exam_bank_quiz.dart';
import 'package:michi/features/jpt/jpt_audio_controller.dart';

import 'support/guest_test_support.dart'
    show GuestFixture, closeFixture, pumpUntil;
import 'support/jpt_fakes.dart' show FakeJptAudioBackend;

const _finish = ValueKey('bank-finish');
const _answer = ValueKey('bank-choice-bilingual-test-correct');
const _wrong = ValueKey('bank-choice-bilingual-test-wrong');

StudyQuestion _question({
  String id = 'bilingual-test',
  required String format,
  required String prompt,
  required List<String> options,
  BankSection section = BankSection.vocabulary,
  Map<String, String> explanations = const {},
}) => StudyQuestion(
  id: id,
  exam: 'jlpt',
  level: 'N5',
  category: section.title,
  type: section == BankSection.listening ? 'audio' : 'single',
  subcategory: format,
  prompt: prompt,
  options: [
    QuestionOption(id: 'correct', text: options[0]),
    QuestionOption(id: 'wrong', text: options[1]),
    QuestionOption(id: 'third', text: options[2]),
    QuestionOption(id: 'fourth', text: options[3]),
  ],
  correctAnswers: const ['correct'],
  explanations: explanations,
  audioAsset: section == BankSection.listening
      ? 'content/jlpt/n5/audio/example.mp3'
      : null,
);

Future<void> _mount(
  WidgetTester tester, {
  required StudyQuestion question,
  BankSection section = BankSection.vocabulary,
  Brightness brightness = Brightness.light,
  BankCourse course = BankCourse.n5,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(480, 1100);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final fixture = (await tester.runAsync(() async {
    final fixture = await GuestFixture.create(
      onboarded: true,
      useBundledQuestions: true,
    );
    await fixture.repo.saveBundledSection(
      PackageManifest(
        id: 'bundled-test-bilingual',
        title: section.title,
        exam: 'jlpt',
        level: 'N5',
        category: section.title,
        version: 1,
        filePath: 'content/test/bilingual.json',
        fileSize: 0,
        checksum: 'bilingual-fixture',
        questionCount: 1,
      ),
      [question],
      downloaded: false,
    );
    return fixture;
  }))!;
  addTearDown(() => closeFixture(tester, fixture));
  final audio = FakeJptAudioBackend();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appProvider.overrideWith((ref) => fixture.app),
        examBankAudioFactoryProvider.overrideWithValue(
          () => JptAudioController(backend: audio),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: michiTheme(brightness),
        locale: const Locale('en'),
        supportedLocales: const [Locale('en'), Locale('ja')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ExamBankQuizScreen(
          course: course,
          section: section,
          questions: [question],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

TextStyle _renderedStyle(WidgetTester tester, Finder finder) {
  final text = tester.widget<Text>(finder);
  return DefaultTextStyle.of(tester.element(finder)).style.merge(text.style);
}

void _expectSmallEnglish(
  WidgetTester tester,
  Finder english, {
  required double japaneseSize,
}) {
  expect(english, findsOneWidget);
  final style = _renderedStyle(tester, english);
  expect(style.fontSize! / japaneseSize, inInclusiveRange(.60, .70));
  final scheme = Theme.of(tester.element(english)).colorScheme;
  expect(style.color, scheme.onSurfaceVariant);
}

Future<void> _answerWrong(WidgetTester tester) async {
  await tester.tap(find.byKey(_wrong));
  await pumpUntil(tester, () {
    final matches = find.byKey(_finish).evaluate();
    if (matches.isEmpty) return false;
    final finish = matches.single.widget;
    return finish is FilledButton && finish.onPressed != null;
  });
}

void _expectJapaneseAnswer(WidgetTester tester) {
  final latinLetter = RegExp('[A-Za-zＡ-Ｚａ-ｚ]');
  final visibleText = tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data ?? text.textSpan!.toPlainText())
      .toList();
  expect(visibleText, everyElement(isNot(matches(latinLetter))));
  expect(find.text('終了'), findsOneWidget);
  expect(
    tester.widget<Icon>(find.byIcon(Icons.check_circle)).semanticLabel,
    '正解',
  );
  expect(tester.widget<Icon>(find.byIcon(Icons.cancel)).semanticLabel, '不正解');
  final tooltips = tester
      .widgetList<Tooltip>(find.byType(Tooltip))
      .map((tooltip) => tooltip.message ?? tooltip.richMessage!.toPlainText());
  expect(tooltips, everyElement(isNot(matches(latinLetter))));
}

void main() {
  testWidgets(
    'JPT jpt-vocab-057 keeps four real Japanese options after a wrong answer',
    (tester) async {
      const choices = ['遠い', 'つまらない', '美味しい', '悲しい'];
      await _mount(
        tester,
        course: BankCourse.jpt,
        question: _question(
          id: 'jpt-vocab-057',
          format: 'meaning_to_word',
          prompt: 'Choose the Japanese word for "far".',
          options: choices,
          explanations: const {'en': 'とおい — far'},
        ),
      );
      for (final text in choices) {
        expect(find.text(text), findsOneWidget);
      }
      Finder options() => find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key as ValueKey<String>).value.startsWith(
              'bank-choice-jpt-vocab-057-',
            ),
      );
      expect(options(), findsNWidgets(4));
      await tester.tap(
        find.byKey(const ValueKey('bank-choice-jpt-vocab-057-wrong')),
      );
      await pumpUntil(
        tester,
        () =>
            find.byKey(_finish).evaluate().isNotEmpty &&
            tester.widget<FilledButton>(find.byKey(_finish)).onPressed != null,
      );
      _expectJapaneseAnswer(tester);
      for (final text in choices) {
        expect(find.text(text), findsOneWidget);
      }
      expect(options(), findsNWidgets(4));
      for (final placeholder in ['選んだ選択肢', 'その他の選択肢', '正解の選択肢']) {
        expect(find.text(placeholder), findsNothing);
      }
      expect(find.text('とおい'), findsOneWidget);
      expect(
        find.ancestor(of: find.text('とおい'), matching: find.byType(SurfaceCard)),
        findsNothing,
      );
    },
  );

  testWidgets(
    'English meaning stem is small and Japanese options stay normal',
    (tester) async {
      const englishStem = 'Which Japanese word means “reflection”?';
      await _mount(
        tester,
        question: _question(
          format: 'meaning_to_word',
          prompt: englishStem,
          options: const ['反射', '反対', '判断', '廃止'],
        ),
      );
      final english = find.text(englishStem);
      final japanese = find.text('次の英語に合う日本語はどれですか。');
      expect(english, findsOneWidget);
      expect(japanese, findsOneWidget);
      final theme = Theme.of(tester.element(english));
      _expectSmallEnglish(
        tester,
        english,
        japaneseSize: _renderedStyle(tester, japanese).fontSize!,
      );
      expect(
        _renderedStyle(tester, find.text('反射')).fontSize,
        theme.textTheme.bodyLarge!.fontSize,
      );
    },
  );

  testWidgets('example translation is a small hint below the Japanese stem', (
    tester,
  ) async {
    const sentence = '英国の南東＿＿＿は人口密度が高い。';
    const hint = 'The South East region of England is densely populated.';
    await _mount(
      tester,
      question: _question(
        format: 'example_sentence',
        prompt:
            'Fill in the blank so the Japanese matches the English.\n'
            '$sentence\n$hint',
        options: const ['地域', '場合', '議論', '印象'],
      ),
    );
    final japanese = find.textContaining(sentence);
    final english = find.textContaining(hint);
    expect(japanese, findsOneWidget);
    _expectSmallEnglish(
      tester,
      english,
      japaneseSize: _renderedStyle(tester, japanese).fontSize!,
    );
    expect(
      tester.getTopLeft(english).dy,
      greaterThan(tester.getTopLeft(japanese).dy),
    );
  });

  testWidgets('kanji reading hint remains small beside normal Japanese', (
    tester,
  ) async {
    const hint = 'to learn by experience';
    await _mount(
      tester,
      section: BankSection.kanji,
      question: _question(
        section: BankSection.kanji,
        format: 'reading_in_word',
        prompt: 'How do you read the whole word 「懲りる」 (“$hint”)?',
        options: const ['こりる', 'おりる', 'たりる', 'かりる'],
      ),
    );
    final japanese = find.textContaining('懲りる');
    final english = find.textContaining(hint);
    expect(japanese, findsOneWidget);
    _expectSmallEnglish(
      tester,
      english,
      japaneseSize: _renderedStyle(tester, japanese).fontSize!,
    );
    expect(
      _renderedStyle(tester, find.text('こりる')).fontSize,
      Theme.of(tester.element(english)).textTheme.bodyLarge!.fontSize,
    );
  });

  testWidgets('kanji meaning has a small English hint and real kanji options', (
    tester,
  ) async {
    const prompt = 'Choose the kanji for "forest".';
    await _mount(
      tester,
      section: BankSection.kanji,
      question: _question(
        section: BankSection.kanji,
        format: 'meaning_to_kanji',
        prompt: prompt,
        options: const ['森', '川', '村', '崖'],
      ),
    );
    _expectSmallEnglish(
      tester,
      find.text(prompt),
      japaneseSize: _renderedStyle(
        tester,
        find.text('次の英語の意味に合う漢字はどれですか。'),
      ).fontSize!,
    );
    for (final choice in ['森', '川', '村', '崖']) {
      expect(find.text(choice), findsOneWidget);
    }
    await _answerWrong(tester);
    _expectJapaneseAnswer(tester);
    for (final choice in ['森', '川', '村', '崖']) {
      expect(find.text(choice), findsOneWidget);
    }
  });

  testWidgets(
    'listening choices are Japanese before and after grading; results stay unchanged',
    (tester) async {
      await _mount(
        tester,
        section: BankSection.listening,
        brightness: Brightness.dark,
        question: _question(
          section: BankSection.listening,
          format: 'sentence_meaning',
          prompt:
              'Listen to the sentence. Choose the matching Japanese sentence '
              'and English meaning.',
          options: const [
            '夜です。\nIt is night.',
            '朝です。\nIt is morning.',
            '雨です。\nIt is raining.',
            '雪です。\nIt is snowing.',
          ],
          explanations: const {
            'ja': '聞こえた文は「夜です。」です。',
            'en': 'The recording says that it is night.',
          },
        ),
      );
      final japanese = find.text('夜です。');
      final english = find.text('It is night.');
      expect(japanese, findsOneWidget);
      expect(english, findsNothing);

      await _answerWrong(tester);
      _expectJapaneseAnswer(tester);
      expect(
        find.descendant(of: find.byKey(_answer), matching: japanese),
        findsOneWidget,
      );
      expect(find.text('聞こえた文は「夜です。」です。'), findsOneWidget);

      await tester.tap(find.byKey(_finish));
      await pumpUntil(tester, () => find.text('Results').evaluate().isNotEmpty);
      expect(find.text('JLPT N5 · Listening'), findsOneWidget);
      expect(find.text('0 / 1'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Correct answers'), findsOneWidget);
      expect(find.text('Play again'), findsOneWidget);
      expect(find.text('Back to sections'), findsOneWidget);
    },
  );
}
