import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/models.dart';
import 'package:michi/features/practice/option_order.dart';

const question = StudyQuestion(
  id: 'randomized-question',
  exam: 'jlpt',
  level: 'N5',
  category: 'Vocabulary',
  type: 'single',
  prompt: 'Choose the correct answer.',
  options: [
    QuestionOption(id: 'a', text: 'Correct answer'),
    QuestionOption(id: 'b', text: 'Second choice'),
    QuestionOption(id: 'c', text: 'Third choice'),
    QuestionOption(id: 'd', text: 'Fourth choice'),
  ],
  correctAnswers: ['a'],
  explanations: {'en': 'Authored explanation.'},
);

void main() {
  test('100 seeded sessions put the correct answer in every row', () {
    final positions = <int>{};
    final orders = <String>{};
    for (var seed = 0; seed < 100; seed++) {
      final order = randomizeOptionOrder([question], random: Random(seed));
      final choices = order[question.id]!;
      expect(choices.toSet(), {'a', 'b', 'c', 'd'});
      expect(choices.length, 4);
      positions.add(choices.indexOf(question.correctAnswers.single));
      orders.add(choices.join(','));
      for (final id in choices) {
        expect(scoreAnswer(question, [id]), id == 'a');
      }
    }
    expect(positions, {0, 1, 2, 3});
    expect(orders.length, greaterThan(10));
    expect(question.options.map((o) => o.id), ['a', 'b', 'c', 'd']);
  });

  test('session JSON and result history retain the displayed choice IDs', () {
    final order = randomizeOptionOrder([question], random: Random(33));
    final persisted = jsonDecode(
      jsonEncode({
        'questionIds': [question.id],
        'optionOrder': order,
        'answers': {
          question.id: ['a'],
        },
      }),
    ) as Map<String, dynamic>;
    expect(persisted['optionOrder'], order);
    final result = HistoryEntry(
      id: 'session-review',
      title: 'Quick practice',
      exam: 'jlpt',
      level: 'N5',
      startedAt: DateTime.utc(2026, 10, 11),
      durationSeconds: 90,
      total: 1,
      correct: 1,
      answers: {
        question.id: ['a'],
      },
      optionOrder: order,
      questionIds: [question.id],
    );
    final restored = HistoryEntry.fromJson(
      jsonDecode(jsonEncode(result.toJson())) as Map<String, dynamic>,
    );
    expect(restored.optionOrder, order);
    expect(restored.answers, result.answers);
    expect(scoreAnswer(question, restored.answers[question.id]!), isTrue);
  });
}
