import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/features/jpt/jpt_models.dart';
import 'package:michi/features/jpt/jpt_repository.dart';
import 'package:michi/features/jpt/jpt_sequence.dart';

JptQuestion question(
  int number, {
  String level = 'N5',
  bool special = false,
  bool active = true,
}) => JptQuestion(
  id: '$level-question-$number',
  level: level,
  hasStar: level == 'N5',
  sourceTest: '$level-original-test',
  sourceQuestionNo: number,
  questionType: special ? 'imageAudio' : 'normal',
  promptText: 'Choose the matching original example $number.',
  options: const ['First', 'Second', 'Third', 'Fourth'],
  correctIndex: number % 4,
  imagePath: special ? '/jpt/$level/images/question-$number.png' : null,
  audioPath: special ? '/jpt/$level/audio/question-$number.mp3' : null,
  explanation: const {'en': 'Original explanation.', 'ne': 'नेपाली व्याख्या।'},
  isActive: active,
);

List<JptQuestion> pool({
  int normal = 12,
  int special = 3,
  String level = 'N5',
}) => [
  for (var i = 1; i <= normal; i++) question(i, level: level),
  for (var i = 1; i <= special; i++)
    question(normal + i, level: level, special: true),
];

JptQuestion changed(JptQuestion original, Map<String, dynamic> fields) =>
    JptQuestion.fromJson({...original.toJson(), ...fields});

void main() {
  group('JPT question schema', () {
    test('valid N4/N5 questions round-trip with multilingual explanations', () {
      for (final level in ['N4', 'N5']) {
        final original = question(1, level: level, special: true);
        final restored = JptQuestion.fromJson(original.toJson());
        expect(restored.toJson(), original.toJson());
        expect(restored.explanationFor('ne-NP'), 'नेपाली व्याख्या।');
        expect(restored.explanationFor('ko'), 'Original explanation.');
      }
    });

    test('a Firestore document ID fills a missing question ID', () {
      final data = question(1).toJson()..remove('id');
      expect(JptQuestion.fromJson(data, id: 'remote-id').id, 'remote-id');
    });

    test('a mismatched Firestore document ID is rejected', () {
      expect(
        () => JptQuestion.fromJson(question(1).toJson(), id: 'wrong-id'),
        throwsA(isA<JptValidationException>()),
      );
    });

    test('N5 must have a star and N4 must not have a star', () {
      expect(
        () => changed(question(1), {'hasStar': false}),
        throwsA(isA<JptValidationException>()),
      );
      expect(
        () => changed(question(1, level: 'N4'), {'hasStar': true}),
        throwsA(isA<JptValidationException>()),
      );
    });

    test('N1–N3 models are extensible without inferring Elementary levels', () {
      for (final level in ['N1', 'N2', 'N3']) {
        expect(() => question(1, level: level).validate(), returnsNormally);
        expect(
          () => changed(question(1, level: level), {
            'sourceTest': 'JPTElementarySampleTest',
          }),
          throwsA(isA<JptValidationException>()),
        );
      }
    });

    test('exactly four distinct non-empty string options are required', () {
      for (final options in [
        <String>[],
        ['A', 'B', 'C'],
        ['A', 'B', 'C', 'D', 'E'],
        ['A', ' ', 'C', 'D'],
        ['A', 'A ', 'C', 'D'],
        <Object>['A', 2, 'C', 'D'],
      ]) {
        expect(
          () => changed(question(1), {'options': options}),
          throwsA(isA<JptValidationException>()),
        );
      }
    });

    test('correctIndex must be an integer in the 0–3 range', () {
      for (final value in [-1, 4, 1.5, '1', null]) {
        expect(
          () => changed(question(1), {'correctIndex': value}),
          throwsA(isA<JptValidationException>()),
        );
      }
      for (var value = 0; value < 4; value++) {
        expect(
          changed(question(1), {'correctIndex': value}).correctIndex,
          value,
        );
      }
    });

    test('identity, level, source number and question type are validated', () {
      for (final invalid in <Map<String, dynamic>>[
        {'id': ''},
        {'exam': 'JLPT'},
        {'level': 'N6'},
        {'sourceTest': ' '},
        {'sourceQuestionNo': 0},
        {'sourceQuestionNo': 1.2},
        {'hasStar': 'true'},
        {'questionType': 'unknown'},
        {'promptText': null},
        {'explanation': 'not a language map'},
      ]) {
        expect(
          () => changed(question(1), invalid),
          throwsA(isA<JptValidationException>()),
        );
      }
    });

    test('image/audio combination is based on both media paths', () {
      final combined = changed(question(1), {
        'questionType': 'reading',
        'imagePath': '/jpt/N5/images/one.png',
        'audioPath': '/jpt/N5/audio/one.mp3',
      });
      expect(combined.hasImageAndAudio, isTrue);
      final listening = changed(question(1), {
        'questionType': 'listening',
        'audioPath': '/jpt/N5/audio/one.mp3',
      });
      expect(listening.hasAudio, isTrue);
      expect(listening.hasImageAndAudio, isFalse);
      expect(
        () => changed(question(1, special: true), {'audioPath': null}),
        throwsA(isA<JptValidationException>()),
      );
    });

    test(
      'unavailable URLs stay data-valid so the UI can show media errors',
      () {
        final missing = changed(question(1, special: true), {
          'imagePath': 'https://example.com/missing-image.png',
          'audioPath': 'https://example.com/missing-audio.mp3',
        });
        expect(() => missing.validate(), returnsNormally);
        expect(
          () => changed(question(1), {'audioPath': ''}),
          throwsA(isA<JptValidationException>()),
        );
      },
    );

    test('non-original content cannot claim original rights', () {
      expect(
        () => changed(question(1), {'sourceType': 'provider'}),
        throwsA(isA<JptValidationException>()),
      );
      expect(
        changed(question(1), {
          'sourceType': 'provider',
          'rightsStatus': 'licensed',
        }).rightsStatus,
        'licensed',
      );
      expect(
        () => changed(question(1), {'rightsStatus': 'unknown'}),
        throwsA(isA<JptValidationException>()),
      );
    });

    test('duplicate IDs and duplicate source references are rejected', () {
      final first = question(1);
      final duplicateId = changed(question(2), {'id': first.id});
      final duplicateSource = changed(question(2), {'sourceQuestionNo': 1});
      expect(
        () => validateJptQuestions([first, duplicateId]),
        throwsA(isA<JptValidationException>()),
      );
      expect(
        () => validateJptQuestions([first, duplicateSource]),
        throwsA(isA<JptValidationException>()),
      );
      expect(
        () => validateJptQuestions([first, question(1, level: 'N4')]),
        returnsNormally,
      );
      expect(
        () => validateJptQuestions([question(1, level: 'N4')], level: 'N5'),
        throwsA(isA<JptValidationException>()),
      );
    });

    test('option shuffling preserves the answer and varies its row', () {
      final original = question(1);
      final correctText = original.options[original.correctIndex];
      final positions = <int>{};
      for (var seed = 0; seed < 80; seed++) {
        final shuffled = original.shuffledOptions(random: Random(seed));
        positions.add(shuffled.correctIndex);
        expect(shuffled.options.toSet(), original.options.toSet());
        expect(shuffled.options[shuffled.correctIndex], correctText);
        expect(JptConfig.marksForAnswer(shuffled, shuffled.correctIndex), 2);
      }
      expect(positions, {0, 1, 2, 3});
      expect(original.options, ['First', 'Second', 'Third', 'Fourth']);
      expect(original.correctIndex, 1);
    });
  });

  group('JPT levels', () {
    test(
      'new levels require positive marks before they can become available',
      () {
        final metadata = {
          'level': 'N3',
          'title': 'JPT N3',
          'order': 3,
          'marksPerQuestion': 5,
          'questionCount': 12,
          'isComingSoon': false,
          'isActive': true,
        };
        expect(JptLevel.fromJson(metadata).isAvailable, isTrue);
        expect(
          () => JptLevel.fromJson({...metadata, 'marksPerQuestion': 0}),
          throwsA(isA<JptValidationException>()),
        );
        expect(
          JptLevel.fromJson({
            ...metadata,
            'marksPerQuestion': 0,
            'isComingSoon': true,
          }).isAvailable,
          isFalse,
        );
      },
    );

    test('N1–N5 metadata can be read and round-tripped', () {
      for (var i = 0; i < JptConfig.levels.length; i++) {
        final name = JptConfig.levels[i];
        final level = JptLevel(
          level: name,
          title: 'JPT $name',
          order: i + 1,
          marksPerQuestion: JptConfig.marksForLevel(name),
          questionCount: i < 3 ? 0 : 14,
          isComingSoon: i < 3,
        );
        final restored = JptLevel.fromJson(level.toJson(), id: name);
        expect(restored.toJson(), level.toJson());
        expect(restored.isAvailable, i >= 3);
      }
    });

    test('invalid counts and N4/N5 marks are rejected', () {
      final base = JptLevel(
        level: 'N5',
        title: 'JPT N5',
        order: 5,
        marksPerQuestion: 2,
        questionCount: 14,
        isComingSoon: false,
      ).toJson();
      for (final invalid in <Map<String, dynamic>>[
        {'questionCount': -1},
        {'marksPerQuestion': 3},
        {'order': -1},
        {'title': ' '},
      ]) {
        expect(
          () => JptLevel.fromJson({...base, ...invalid}),
          throwsA(isA<JptValidationException>()),
        );
      }
    });

    test(
      'an empty or inactive level is unavailable even without coming soon',
      () {
        const empty = JptLevel(
          level: 'N5',
          title: 'JPT N5',
          order: 5,
          marksPerQuestion: 2,
          questionCount: 0,
          isComingSoon: false,
        );
        const inactive = JptLevel(
          level: 'N5',
          title: 'JPT N5',
          order: 5,
          marksPerQuestion: 2,
          questionCount: 14,
          isComingSoon: false,
          isActive: false,
        );
        expect(empty.isAvailable, isFalse);
        expect(inactive.isAvailable, isFalse);
      },
    );
  });

  group('JPT marks', () {
    test('future level marks come from metadata while N4/N5 stay fixed', () {
      final future = question(1, level: 'N3');
      expect(
        JptConfig.marksForAnswer(
          future,
          future.correctIndex,
          configuredMarks: 5,
        ),
        5,
      );
      expect(JptConfig.marksForAnswer(future, 0, configuredMarks: 5), 0);
      final score = JptQuizScore.fromAnswers(
        level: 'N3',
        questions: [future],
        answers: {future.id: future.correctIndex},
        configuredMarks: 5,
      );
      expect(score.marksPerQuestion, 5);
      expect(score.marksScored, 5);
      expect(score.totalPossible, 5);
      expect(score.percentage, 100);
      expect(
        () => JptQuizScore.fromAnswers(
          level: 'N3',
          questions: [future],
          answers: const {},
        ),
        throwsA(isA<JptValidationException>()),
      );
      for (final level in ['N4', 'N5']) {
        expect(
          () => JptConfig.marksForLevel(level, configuredMarks: 9),
          throwsA(isA<JptValidationException>()),
        );
      }
      expect(
        () => JptConfig.marksForLevel('N3', configuredMarks: -1),
        throwsA(isA<JptValidationException>()),
      );
    });

    test('normal and image+audio questions award N5 +2 or N4 +3', () {
      for (final special in [false, true]) {
        for (final level in ['N5', 'N4']) {
          final q = question(1, level: level, special: special);
          expect(
            JptConfig.marksForAnswer(q, q.correctIndex),
            level == 'N5' ? 2 : 3,
          );
          expect(JptConfig.marksForAnswer(q, 0), 0);
        }
      }
    });

    test('partial and final scores retain the full possible total', () {
      for (final level in ['N5', 'N4']) {
        final questions = pool(normal: 2, special: 1, level: level);
        final marks = level == 'N5' ? 2 : 3;
        final partial = JptQuizScore.fromAnswers(
          level: level,
          questions: questions,
          answers: {questions.first.id: questions.first.correctIndex},
        );
        expect(partial.marksScored, marks);
        expect(partial.totalPossible, marks * 3);
        expect(partial.correct, 1);
        expect(partial.answered, 1);
        final result = JptQuizScore.fromAnswers(
          level: level,
          questions: questions,
          answers: {
            questions[0].id: questions[0].correctIndex,
            questions[1].id: (questions[1].correctIndex + 1) % 4,
            questions[2].id: questions[2].correctIndex,
          },
        );
        expect(result.marksScored, marks * 2);
        expect(result.totalPossible, marks * 3);
        expect(result.correct, 2);
        expect(result.total, 3);
        expect(result.answered, 3);
        expect(result.percentage, closeTo(200 / 3, 0.00001));
      }
    });

    test('empty results are zero and unknown answers fail validation', () {
      final empty = JptQuizScore.fromAnswers(
        level: 'N5',
        questions: const [],
        answers: const {},
      );
      expect(empty.marksScored, 0);
      expect(empty.totalPossible, 0);
      expect(empty.percentage, 0);
      expect(
        () => JptQuizScore.fromAnswers(
          level: 'N5',
          questions: [question(1)],
          answers: const {'unknown': 0},
        ),
        throwsA(isA<JptValidationException>()),
      );
      expect(
        () => JptConfig.marksForAnswer(question(1), -1),
        throwsA(isA<JptValidationException>()),
      );
    });
  });

  group('JPT mixed question ordering', () {
    test('specials appear at Q4, Q9 and Q13 with adequate pools', () {
      final ordered = buildJptSequence(pool(), level: 'N5', random: Random(2));
      expect(
        [
          for (var i = 0; i < ordered.length; i++)
            if (ordered[i].hasImageAndAudio) i + 1,
        ],
        [4, 9, 13],
      );
      expect(ordered.length, 15);
      expect(ordered.map((q) => q.id).toSet().length, ordered.length);
    });

    test('normal and special pools shuffle independently across replays', () {
      final source = pool(normal: 20, special: 5);
      final normalOrders = <String>{};
      final specialOrders = <String>{};
      for (var seed = 0; seed < 20; seed++) {
        final ordered = buildJptSequence(
          source,
          level: 'N5',
          random: Random(seed),
        );
        normalOrders.add(
          ordered.where((q) => !q.hasImageAndAudio).map((q) => q.id).join(','),
        );
        specialOrders.add(
          ordered.where((q) => q.hasImageAndAudio).map((q) => q.id).join(','),
        );
        expect(ordered.map((q) => q.id).toSet().length, source.length);
      }
      expect(normalOrders.length, greaterThan(1));
      expect(specialOrders.length, greaterThan(1));
      expect(source.first.id, 'N5-question-1');
    });

    test('a mixed input never places another level in the chosen quiz', () {
      final source = [...pool(level: 'N4'), ...pool(level: 'N5')];
      for (final level in ['N4', 'N5']) {
        final ordered = buildJptSequence(
          source,
          level: level,
          random: Random(1),
        );
        expect(ordered.length, 15);
        expect(ordered.every((q) => q.level == level), isTrue);
      }
    });

    test('inactive questions never enter the quiz', () {
      final ordered = buildJptSequence([
        question(1, active: false),
        question(2),
      ], level: 'N5');
      expect(ordered.map((q) => q.id), ['N5-question-2']);
    });

    test(
      'pool exhaustion, zero-special, zero-normal and empty pools are safe',
      () {
        for (var normal = 0; normal <= 14; normal++) {
          for (var special = 0; special <= 7; special++) {
            final source = pool(normal: normal, special: special);
            final ordered = buildJptSequence(
              source,
              level: 'N5',
              random: Random(normal * 100 + special),
            );
            expect(ordered.length, normal + special);
            expect(ordered.map((q) => q.id).toSet().length, ordered.length);
            expect(
              ordered.map((q) => q.id).toSet(),
              source.map((q) => q.id).toSet(),
            );
            for (var i = 1; i < ordered.length; i++) {
              if (ordered[i - 1].hasImageAndAudio &&
                  ordered[i].hasImageAndAudio) {
                expect(
                  ordered.skip(i).any((q) => !q.hasImageAndAudio),
                  isFalse,
                  reason:
                      'Specials can touch only after normals are exhausted.',
                );
              }
            }
          }
        }
      },
    );

    test(
      'one-medium questions are normal and both-medium questions are special',
      () {
        final source = [
          for (var i = 1; i <= 3; i++)
            changed(question(i), {'audioPath': '/jpt/N5/audio/$i.mp3'}),
          changed(question(4), {
            'questionType': 'reading',
            'imagePath': '/jpt/N5/images/4.png',
            'audioPath': '/jpt/N5/audio/4.mp3',
          }),
        ];
        final ordered = buildJptSequence(source, level: 'N5');
        expect(ordered.take(3).any((q) => q.hasImageAndAudio), isFalse);
        expect(ordered.last.hasImageAndAudio, isTrue);
      },
    );

    test('duplicate IDs fail before a sequence can repeat a question', () {
      expect(
        () => buildJptSequence([question(1), question(1)], level: 'N5'),
        throwsA(isA<JptValidationException>()),
      );
    });
  });

  group('JPT Hosting URL resolution', () {
    final repository = FirebaseJptRepository();

    test('relative paths use the separate free Hosting media site', () async {
      expect(
        await repository.resolveMediaUrl('/jpt/N5/images/one.png'),
        'https://michi-jpt-media-20261013.web.app/jpt/N5/images/one.png',
      );
      expect(
        await repository.resolveMediaUrl('jpt/N4/audio/one.mp3'),
        'https://michi-jpt-media-20261013.web.app/jpt/N4/audio/one.mp3',
      );
    });

    test(
      'media base is configurable and absolute HTTPS remains supported',
      () async {
        final alternate = FirebaseJptRepository(
          mediaBaseUrl: 'https://michi-japan-prep-20261013.web.app',
        );
        expect(
          await alternate.resolveMediaUrl('/jpt/N4/images/one.png'),
          'https://michi-japan-prep-20261013.web.app/jpt/N4/images/one.png',
        );
        expect(
          await repository.resolveMediaUrl('https://example.com/audio.mp3'),
          'https://example.com/audio.mp3',
        );
      },
    );

    test(
      'unsafe schemes, path traversal and unrelated relative paths fail',
      () async {
        for (final path in [
          '',
          'http://example.com/audio.mp3',
          'file:///private/audio.mp3',
          'https://user:secret@example.com/audio.mp3',
          '//example.com/jpt/audio.mp3',
          '/private_source/jpt/source.zip',
          '/jpt/../private_source/one.mp3',
          '/jpt/%2E%2E/private_source/one.mp3',
          '/jpt/N5/%2f../private_source/one.mp3',
          '/jpt/N5/%5c..%5cprivate_source/one.mp3',
          '/jpt/N5/audio/one.mp3?secret=value',
          r'/jpt/N5\audio\one.mp3',
        ]) {
          await expectLater(
            repository.resolveMediaUrl(path),
            throwsA(isA<JptLoadException>()),
            reason: path,
          );
        }
      },
    );
  });

  test(
    'the authored Firebase pilot/final seed satisfies the actual schema',
    () {
      final data = jsonDecode(
        File('firebase/jpt/questions.original.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final rawQuestions = (data['questions'] as List)
          .map((value) => Map<String, dynamic>.from(value as Map))
          .toList();
      final questions = rawQuestions.map(JptQuestion.fromJson).toList();
      validateJptQuestions(questions);
      expect(data['mediaBaseUrl'], 'https://michi-jpt-media-20261013.web.app');
      expect(questions.every((q) => q.sourceType == 'original'), isTrue);
      expect(questions.every((q) => q.rightsStatus == 'original'), isTrue);
      for (final level in ['N4', 'N5']) {
        final pilot = rawQuestions
            .where((q) => q['level'] == level && q['releaseStage'] == 'pilot')
            .map(JptQuestion.fromJson)
            .toList();
        expect(pilot.length, greaterThanOrEqualTo(5));
        expect(
          pilot.where((q) => q.hasImageAndAudio).length,
          greaterThanOrEqualTo(2),
        );
        final all = questions.where((q) => q.level == level).toList();
        final sequence = buildJptSequence(all, level: level, random: Random(2));
        final specialPositions = [
          for (var i = 0; i < sequence.length; i++)
            if (sequence[i].hasImageAndAudio) i + 1,
        ];
        expect(specialPositions.take(3), [4, 9, 13]);
      }
    },
  );
}
