import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/models.dart';
import 'package:michi/core/study_repository.dart';
import 'package:michi/features/practice/mock_builder.dart';

class MemoryQuestions implements StudyRepository {
  MemoryQuestions(this.bank);
  final List<StudyQuestion> bank;
  final List<int> requestedLimits = [];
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
  }) async {
    requestedLimits.add(limit);
    return bank
        .where(
          (question) =>
              (exam == null || question.exam == exam) &&
              (level == null || question.level == level) &&
              (category == null || question.category == category) &&
              (fieldId == null || question.fieldId == fieldId),
        )
        .skip(offset)
        .take(limit)
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StudyQuestion question(
  String id,
  String category, {
  String exam = 'jlpt',
  String level = 'N5',
  String? audio,
}) => StudyQuestion(
  id: id,
  exam: exam,
  level: level,
  category: category,
  type: audio == null ? 'single' : 'audio',
  prompt: 'Original $id',
  options: const [
    QuestionOption(id: 'a', text: '正解'),
    QuestionOption(id: 'b', text: '選択肢'),
  ],
  correctAnswers: const ['a'],
  explanations: const {'en': 'Original explanation.'},
  audioAsset: audio,
);
Map<String, dynamic> configuration(List<Map<String, dynamic>> sections) => {
  'enabled': true,
  'sections': sections,
};
void main() {
  test(
    'a full mock requires every section count and preserves section boundaries',
    () async {
      final repo = MemoryQuestions([
        question('v1', 'Vocabulary'),
        question('v2', 'Vocabulary'),
        question('g1', 'Grammar'),
      ]);
      final result = await buildMock(
        repo,
        exam: 'jlpt',
        level: 'N5',
        fieldId: '',
        config: configuration([
          {'name': 'Vocabulary', 'minutes': 20, 'questionCount': 2},
          {'name': 'Grammar', 'minutes': 10, 'questionCount': 1},
        ]),
      );
      expect(result.ready, isTrue);
      expect(result.questionIds.length, 3);
      expect(result.sections.first['startIndex'], 0);
      expect(result.sections.first['endIndex'], 2);
      expect(result.sections.last['startIndex'], 2);
      expect(result.sections.last['endIndex'], 3);
      expect(repo.requestedLimits.every((limit) => limit <= 500), isTrue);
    },
  );
  test('missing count or timing is an explicit administrator issue', () async {
    final result = await buildMock(
      MemoryQuestions([question('q', 'Vocabulary')]),
      exam: 'jlpt',
      level: 'N5',
      fieldId: '',
      config: configuration([
        {'name': 'Vocabulary', 'minutes': 20},
      ]),
    );
    expect(result.ready, isFalse);
    expect(result.issues.single, contains('administrator'));
    expect(result.questionIds, isEmpty);
  });
  test('listening excludes transcript-only questions and blocks an incomplete mock', () async {
    final repo = MemoryQuestions([
      question('a', 'Listening', audio: 'media/listening/a.mp3'),
      question('b', 'Listening'),
    ]);
    final result = await buildMock(
      repo,
      exam: 'jlpt',
      level: 'N5',
      fieldId: '',
      config: configuration([
        {'name': 'Listening', 'minutes': 30, 'questionCount': 2},
      ]),
    );
    expect(result.ready, isFalse);
    expect(result.questionIds, ['a']);
    expect(result.issues.single, contains('1 are available'));
  });
  test(
    'overlapping categories cannot reuse a question in different sections',
    () async {
      final repo = MemoryQuestions([
        question('a', 'Grammar'),
        question('b', 'Grammar'),
      ]);
      final result = await buildMock(
        repo,
        exam: 'jlpt',
        level: 'N5',
        fieldId: '',
        config: configuration([
          {
            'name': 'Grammar 1',
            'categories': ['Grammar'],
            'minutes': 10,
            'questionCount': 2,
          },
          {
            'name': 'Grammar 2',
            'categories': ['Grammar'],
            'minutes': 10,
            'questionCount': 1,
          },
        ]),
      );
      expect(result.ready, isFalse);
      expect(result.questionIds.toSet().length, result.questionIds.length);
      expect(result.sections.last['availableCount'], 0);
    },
  );
  test('JPT named reading section includes grammar and vocabulary while listening needs real audio', () async {
    final bank = [
      for (var i = 0; i < 100; i++)
        question(
          'l$i',
          'Listening',
          exam: 'jpt',
          level: '',
          audio: 'media/jpt/l$i.mp3',
        ),
      for (var i = 0; i < 40; i++)
        question('g$i', 'Grammar', exam: 'jpt', level: ''),
      for (var i = 0; i < 30; i++)
        question('v$i', 'Vocabulary', exam: 'jpt', level: ''),
      for (var i = 0; i < 30; i++)
        question('r$i', 'Reading', exam: 'jpt', level: ''),
    ];
    final result = await buildMock(
      MemoryQuestions(bank),
      exam: 'jpt',
      level: '',
      fieldId: '',
      config: configuration([
        {'name': 'Listening', 'minutes': 45, 'questionCount': 100},
        {'name': 'Reading', 'minutes': 50, 'questionCount': 100},
      ]),
    );
    expect(result.ready, isTrue);
    expect(result.questionIds.length, 200);
    expect(result.sections.last['endIndex'], 200);
  });
}
