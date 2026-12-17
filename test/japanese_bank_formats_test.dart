import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/models.dart';
import 'package:michi/features/exam_bank/bank_question_text.dart';

void main() {
  test('invalid English-only options are reported instead of replaced', () {
    const question = StudyQuestion(
      id: 'invalid-option',
      exam: 'jpt',
      category: 'Vocabulary',
      type: 'single',
      prompt: 'Choose a word.',
      options: [],
      correctAnswers: [],
    );
    expect(
      () => bankOption(question, const QuestionOption(id: 'a', text: 'far')),
      throwsFormatException,
    );
    expect(
      () => bankOption(question, const QuestionOption(id: 'a', text: '')),
      throwsFormatException,
    );
  });
  test(
    'all banks keep their counts and have distinct Japanese answer choices',
    () {
      const counts = {
        'jlpt/n5': 84,
        'jlpt/n4': 131,
        'jlpt/n3': 290,
        'jlpt/n2': 300,
        'jlpt/n1': 150,
        'jft': 130,
        'ssw': 100,
        'jpt': 150,
      };
      for (final entry in counts.entries) {
        for (final section in ['vocabulary', 'kanji']) {
          final rows = (jsonDecode(
            File('content/${entry.key}/$section.json').readAsStringSync(),
          ) as List).cast<Map<String, dynamic>>();
          expect(rows, hasLength(500));
          final types = <String, int>{};
          final signatures = <String>{};
          final positions = <int>{};
          for (final row in rows) {
            final type = row['type'] as String;
            types.update(type, (count) => count + 1, ifAbsent: () => 1);
            final options = (row['options'] as List).cast<String>();
            expect(options, hasLength(4));
            expect(options.toSet(), hasLength(4), reason: row['id']);
            for (final option in options) {
              expect(option.trim(), isNotEmpty, reason: row['id']);
              expect(option, matches(RegExp(r'[\u3040-\u30ff\u3400-\u9fff]')));
              expect(option, isNot(matches(RegExp(r'[A-Za-zＡ-Ｚａ-ｚ]'))));
            }
            expect(row['correctIndex'], inInclusiveRange(0, 3));
            positions.add(row['correctIndex'] as int);
            signatures.add(
              '${row['prompt']}|${(options.toList()..sort()).join('|')}',
            );
          }
          expect(signatures, hasLength(500));
          expect(positions, hasLength(4));
          expect(types['word_to_meaning'], isNull);
          expect(types['meaning'], isNull);
          if (section == 'vocabulary') {
            expect(types, {
              'meaning_to_word': 250,
              'reading': 125,
              'example_sentence': 125,
            });
          } else {
            expect(types['meaning_to_kanji'], entry.value);
            expect(types.length, 5);
          }
        }
      }
    },
  );
}
