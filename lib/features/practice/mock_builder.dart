import '../../core/models.dart';
import '../../core/study_repository.dart';

/// Section ranges use an inclusive startIndex and exclusive endIndex. A partial
/// content bank is described explicitly and can never start a full mock.
class MockBuild {
  const MockBuild({
    required this.questionIds,
    required this.sections,
    required this.issues,
  });
  final List<String> questionIds;
  final List<Map<String, dynamic>> sections;
  final List<String> issues;
  bool get ready => issues.isEmpty;
}

Future<MockBuild> buildMock(
  StudyRepository repo, {
  required String exam,
  required String level,
  required String fieldId,
  required Map<String, dynamic> config,
}) async {
  final issues = <String>[];
  final ids = <String>[];
  final sections = <Map<String, dynamic>>[];
  MockBuild result() => MockBuild(
    questionIds: List.unmodifiable(ids),
    sections: List.unmodifiable(sections),
    issues: List.unmodifiable(issues),
  );
  if (!{'jlpt', 'jpt', 'jft', 'ssw'}.contains(exam)) {
    issues.add('Choose a supported examination before building a full mock.');
    return result();
  }
  if (config['enabled'] == false) {
    issues.add('This examination is disabled by the administrator.');
    return result();
  }
  if (config['exam'] != null && config['exam'] != exam) {
    issues.add('The selected examination and its configuration do not match.');
    return result();
  }
  if (exam == 'jlpt' && !{'N5', 'N4', 'N3', 'N2', 'N1'}.contains(level)) {
    issues.add('Choose a JLPT level before building a full mock.');
    return result();
  }
  if (exam == 'ssw' && fieldId.trim().isEmpty) {
    issues.add('Choose an SSW field before building a full mock.');
    return result();
  }
  final raw = config['sections'];
  if (raw is! List || raw.isEmpty) {
    issues.add(
      'An administrator must configure examination sections, question counts and timings.',
    );
    return result();
  }
  final selected = <String>{};
  final cache = <String, List<StudyQuestion>>{};
  for (var i = 0; i < raw.length; i++) {
    if (raw[i] is! Map) {
      issues.add(
        'Section ${i + 1} has invalid configuration. Ask an administrator to update it.',
      );
      continue;
    }
    final section = Map<String, dynamic>.from(raw[i] as Map);
    final title = (section['title'] ?? section['name'] ?? 'Section ${i + 1}')
        .toString();
    final count = _positiveInteger(section['questionCount']);
    final minutes = _positiveInteger(section['minutes']);
    if (count == null || minutes == null) {
      issues.add(
        '$title: an administrator must set a positive question count and time limit.',
      );
      continue;
    }
    if (count > 500 || minutes > 360) {
      issues.add(
        '$title: the configured section exceeds 500 questions or six hours. Ask an administrator to split it.',
      );
      continue;
    }
    final explicit = section['categories'];
    final categories = explicit is List
        ? explicit
              .whereType<String>()
              .map(_canonicalCategory)
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList()
        : _categoriesFor(title, exam);
    if (categories.isEmpty) {
      issues.add(
        '$title: an administrator must configure the question categories.',
      );
      continue;
    }
    final audioRequired =
        section['requireAudio'] == true || categories.contains('Listening');
    final candidates = <String, StudyQuestion>{};
    for (final category in categories) {
      try {
        final bank = cache[category] ??= await repo.questions(
          exam: exam,
          level: exam == 'jlpt' ? level : null,
          fieldId: exam == 'ssw' ? fieldId : null,
          category: category,
          limit: 500,
        );
        for (final question in bank) {
          if (selected.contains(question.id)) continue;
          if (audioRequired &&
              (question.audioAsset == null ||
                  question.audioAsset!.trim().isEmpty)) {
            continue;
          }
          candidates[question.id] = question;
        }
      } catch (_) {
        issues.add(
          '$title: downloaded $category content could not be read. Retry after checking the content package.',
        );
      }
    }
    final available = candidates.values.toList()..shuffle();
    if (available.length < count) {
      issues.add(
        '$title needs $count unique${audioRequired ? ' recorded-audio' : ''} questions; ${available.length} are available. Download additional reviewed content.',
      );
    }
    final start = ids.length;
    for (final question in available.take(count)) {
      selected.add(question.id);
      ids.add(question.id);
    }
    sections.add({
      'title': title,
      'startIndex': start,
      'endIndex': ids.length,
      'minutes': minutes,
      'questionCount': count,
      'availableCount': ids.length - start,
      'requireAudio': audioRequired,
    });
  }
  return result();
}

int? _positiveInteger(dynamic value) {
  if (value is! num || !value.isFinite || value < 1 || value.toInt() != value) {
    return null;
  }
  return value.toInt();
}

String _canonicalCategory(String value) {
  const categories = [
    'Vocabulary',
    'Kanji',
    'Grammar',
    'Reading',
    'Listening',
    'Workplace',
    'Safety',
    'Industry',
    'Tools',
    'Procedures',
    'Signs',
  ];
  for (final category in categories) {
    if (category.toLowerCase() == value.trim().toLowerCase()) return category;
  }
  // The content system permits newly introduced SSW categories. Explicit admin
  // category names remain valid rather than being locked to a static taxonomy.
  return value.trim();
}

List<String> _categoriesFor(String title, String exam) {
  final name = title.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (name.contains('listening')) return ['Listening'];
  if (name.contains('languageknowledge')) {
    return ['Vocabulary', 'Kanji', 'Grammar', 'Reading'];
  }
  if (name.contains('grammar') && name.contains('reading')) {
    return ['Grammar', 'Reading'];
  }
  if (name == 'reading' || name == 'readingcomprehension') {
    return exam == 'jpt' ? ['Vocabulary', 'Grammar', 'Reading'] : ['Reading'];
  }
  if (name.contains('vocabulary')) return ['Vocabulary', 'Kanji'];
  if (name.contains('conversation') || name.contains('expression')) {
    return ['Grammar', 'Workplace'];
  }
  if (name == 'grammar') return ['Grammar'];
  return [];
}
