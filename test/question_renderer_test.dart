import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:michi/core/models.dart';
import 'package:michi/core/theme/app_theme.dart';
import 'package:michi/features/practice/question_renderer.dart';

StudyQuestion question(
  String type, {
  String? image,
  String? audio,
  String passage = '',
}) => StudyQuestion(
  id: 'render-$type',
  exam: 'jlpt',
  level: 'N5',
  category: 'Vocabulary',
  type: type,
  prompt: '正しい答えを選んでください。',
  furigana: 'ただしい こたえ',
  passage: passage,
  translations: const {
    'en': 'Choose the correct answer.',
    'ne': 'सही उत्तर छान्नुहोस्।',
  },
  explanations: const {'en': 'The first answer is correct.'},
  options: const [
    QuestionOption(id: 'a', text: 'First answer'),
    QuestionOption(id: 'b', text: 'Second answer'),
    QuestionOption(id: 'c', text: 'Third answer'),
  ],
  correctAnswers: type == 'multiple'
      ? ['a', 'c']
      : type == 'matching' || type == 'ordering'
      ? ['c', 'b', 'a']
      : ['a'],
  imageAsset: image,
  audioAsset: audio,
);

Future<void> render(
  WidgetTester tester,
  StudyQuestion q,
  ValueChanged<List<String>> changed, {
  List<String> answer = const [],
  bool locked = false,
  bool revealed = false,
  bool furigana = true,
  bool showTranslation = true,
  bool examMode = false,
  String language = 'en',
  String uiLanguage = 'en',
  List<String>? optionOrder,
}) async {
  var selected = answer;
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: michiTheme(Brightness.light),
        locale: Locale(uiLanguage),
        supportedLocales: const [Locale('en'), Locale('ne')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: StatefulBuilder(
                builder: (context, setState) => QuestionRenderer(
                  question: q,
                  answer: selected,
                  onChanged: (value) {
                    setState(() => selected = value);
                    changed(value);
                  },
                  locked: locked,
                  revealed: revealed,
                  furigana: furigana,
                  showTranslation: showTranslation,
                  examMode: examMode,
                  optionOrder: optionOrder,
                  translationLanguage: language,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Nepali practice instructions preserve Japanese question content',
    (tester) async {
      await render(
        tester,
        question('fill'),
        (_) {},
        uiLanguage: 'ne',
        language: 'ne',
      );
      expect(find.text('तपाईंको उत्तर'), findsOneWidget);
      expect(find.text('छुटेको शब्द वा अभिव्यक्ति लेख्नुहोस्'), findsOneWidget);
      expect(find.text('正しい答えを選んでください。'), findsOneWidget);
      expect(find.text('सही उत्तर छान्नुहोस्।'), findsOneWidget);
      await render(tester, question('multiple'), (_) {}, uiLanguage: 'ne');
      expect(find.text('सबै सही उत्तर छान्नुहोस्।'), findsOneWidget);
      expect(find.text('First answer'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'shuffled rows select stable IDs and retain their order in review',
    (tester) async {
      final q = question('single');
      List<String> answer = [];
      const order = ['c', 'b', 'a'];
      await render(tester, q, (a) => answer = a, optionOrder: order);
      expect(
        tester.getTopLeft(find.text('Third answer')).dy,
        lessThan(tester.getTopLeft(find.text('First answer')).dy),
      );
      await tester.tap(find.text('First answer'));
      await tester.pump();
      expect(answer, ['a']);
      expect(scoreAnswer(q, answer), isTrue);
      await render(
        tester,
        q,
        (a) => answer = a,
        answer: answer,
        optionOrder: order,
        locked: true,
        revealed: true,
      );
      expect(
        tester.getTopLeft(find.text('Third answer')).dy,
        lessThan(tester.getTopLeft(find.text('First answer')).dy),
      );
      await tester.tap(find.text('Third answer'));
      await tester.pump();
      expect(answer, ['a']);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    },
  );
  testWidgets(
    'single selection replaces the previous option, and locked review cannot change it',
    (tester) async {
      List<String> answer = [];
      await render(tester, question('single'), (a) => answer = a);
      await tester.tap(find.text('First answer'));
      await tester.pump();
      expect(answer, ['a']);
      await tester.tap(find.text('Second answer'));
      await tester.pump();
      expect(answer, ['b']);
      await render(
        tester,
        question('single'),
        (a) => answer = a,
        answer: answer,
        locked: true,
        revealed: true,
      );
      await tester.tap(find.text('Third answer'));
      await tester.pump();
      expect(answer, ['b']);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsOneWidget);
    },
  );
  testWidgets(
    'multiple selection toggles independently and scores an unordered set',
    (tester) async {
      List<String> answer = [];
      final q = question('multiple');
      await render(tester, q, (a) => answer = a);
      await tester.tap(find.text('Third answer'));
      await tester.pump();
      await tester.tap(find.text('First answer'));
      await tester.pump();
      expect(answer, ['c', 'a']);
      expect(scoreAnswer(q, answer), isTrue);
      await tester.tap(find.text('Third answer'));
      await tester.pump();
      expect(answer, ['a']);
      expect(find.text('Select all correct answers.'), findsOneWidget);
    },
  );
  testWidgets('fill input emits authored text and locks after review', (
    tester,
  ) async {
    List<String> answer = [];
    await render(tester, question('fill'), (a) => answer = a);
    await tester.enterText(find.byType(TextField), '学校');
    expect(answer, ['学校']);
    await render(
      tester,
      question('fill'),
      (a) => answer = a,
      answer: answer,
      locked: true,
    );
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
    expect(find.text('学校'), findsOneWidget);
  });
  testWidgets(
    'ordering permits explicit confirmation and dragging changes order',
    (tester) async {
      List<String> answer = [];
      await render(tester, question('ordering'), (a) => answer = a);
      await tester.tap(find.text('Use this order'));
      await tester.pump();
      expect(answer, ['a', 'b', 'c']);
      final handle = find.byIcon(Icons.drag_handle).first;
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, 185));
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(answer, isNot(['a', 'b', 'c']));
      expect(answer.toSet(), {'a', 'b', 'c'});
    },
  );
  testWidgets('matching keeps each selected value in its item position', (
    tester,
  ) async {
    List<String> answer = [];
    final q = question('matching');
    await render(tester, q, (a) => answer = a);
    for (final pair in [
      (0, 'Third answer'),
      (1, 'Second answer'),
      (2, 'First answer'),
    ]) {
      final dropdown = find.byType(DropdownButtonFormField<String>).at(pair.$1);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text(pair.$2).last);
      await tester.pumpAndSettle();
    }
    expect(answer, ['c', 'b', 'a']);
    expect(scoreAnswer(q, answer), isTrue);
  });
  testWidgets(
    'reading, Japanese helper visibility and explanation language are configurable',
    (tester) async {
      await render(
        tester,
        question('reading', passage: '図書館は午後六時に閉まります。'),
        (_) {},
        language: 'ne',
      );
      expect(find.text('図書館は午後六時に閉まります。'), findsOneWidget);
      expect(find.text('सही उत्तर छान्नुहोस्।'), findsOneWidget);
      expect(find.text('ただしい こたえ'), findsOneWidget);
      await render(
        tester,
        question('reading', passage: '図書館は午後六時に閉まります。'),
        (_) {},
        furigana: false,
        showTranslation: false,
      );
      expect(find.text('ただしい こたえ'), findsNothing);
      expect(find.text('Choose the correct answer.'), findsNothing);
    },
  );
  testWidgets('image questions render the bundled original asset', (
    tester,
  ) async {
    await render(
      tester,
      question('image', image: 'assets/images/shop_hours.png'),
      (_) {},
    );
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('Image unavailable'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'audio transcript is hidden before answering and appears during review',
    (tester) async {
      final q = question('audio', passage: '録音の内容は回答後に表示されます。');
      await render(tester, q, (_) {});
      expect(find.text(q.passage), findsNothing);
      await render(tester, q, (_) {}, revealed: true);
      expect(find.text(q.passage), findsOneWidget);
    },
  );
  testWidgets(
    'every discrete option-based question type responds to selection',
    (tester) async {
      for (final type in [
        'vocabulary',
        'kanji',
        'grammar',
        'correction',
        'conversation',
        'trueFalse',
        'timed',
        'audioImage',
      ]) {
        List<String> answer = [];
        await render(tester, question(type), (a) => answer = a);
        await tester.tap(find.text('First answer'));
        await tester.pump();
        expect(answer, ['a'], reason: type);
      }
    },
  );
}
