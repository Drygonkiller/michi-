import 'dart:convert';

/// IDs are stable across package versions so notes and study history survive
/// content updates. All explanatory languages are pre-authored in the package.
class StudyQuestion {
  const StudyQuestion({
    required this.id,
    required this.exam,
    this.level = '',
    this.fieldId = '',
    required this.category,
    required this.type,
    required this.prompt,
    this.furigana = '',
    this.passage = '',
    this.translations = const {},
    this.explanations = const {},
    this.options = const [],
    required this.correctAnswers,
    this.audioAsset,
    this.imageAsset,
    this.tags = const [],
    this.subcategory = '',
    this.difficulty = 1,
    this.estimatedTime = 30,
    this.sourceType = 'original',
    this.sourceReference = '',
    this.copyrightStatus = 'original',
    this.reviewStatus = 'approved',
    this.isPublished = true,
    this.version = 1,
  });

  final String id,
      exam,
      level,
      fieldId,
      category,
      type,
      prompt,
      furigana,
      passage;
  final Map<String, String> translations, explanations;
  final List<QuestionOption> options;
  final List<String> correctAnswers, tags;
  final String? audioAsset, imageAsset;
  final String subcategory, sourceType, sourceReference, copyrightStatus;
  final String reviewStatus;
  final int difficulty, estimatedTime, version;
  final bool isPublished;

  String explanation(String language) =>
      explanations[language] ?? explanations['en'] ?? explanations['ja'] ?? '';
  String translation(String language) => translations[language] ?? '';

  factory StudyQuestion.fromJson(Map<String, dynamic> json) {
    Map<String, String> languages(dynamic value) => value is Map
        ? value.map((k, v) => MapEntry(k.toString(), v.toString()))
        : {};
    return StudyQuestion(
      id: (json['id'] ?? json['questionId'] ?? '').toString(),
      exam: (json['exam'] ?? json['examType'] ?? '').toString().toLowerCase(),
      level: (json['level'] ?? '').toString(),
      fieldId: (json['fieldId'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      type: (json['type'] ?? json['questionType'] ?? 'single').toString(),
      prompt: (json['prompt'] ?? json['questionJapanese'] ?? '').toString(),
      furigana: (json['furigana'] ?? json['questionFurigana'] ?? '').toString(),
      passage: (json['passage'] ?? '').toString(),
      translations: languages(json['translations']),
      explanations: languages(json['explanations']),
      options: ((json['options'] ?? []) as List)
          .map(
            (e) => QuestionOption.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      correctAnswers: ((json['correctAnswers'] ?? []) as List)
          .map((e) => e.toString())
          .toList(),
      audioAsset: json['audioAsset'] as String?,
      imageAsset: json['imageAsset'] as String?,
      tags: ((json['tags'] ?? []) as List).map((e) => e.toString()).toList(),
      subcategory: (json['subcategory'] ?? '').toString(),
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 1,
      estimatedTime: (json['estimatedTime'] as num?)?.toInt() ?? 30,
      sourceType: (json['sourceType'] ?? 'original').toString(),
      sourceReference: (json['sourceReference'] ?? '').toString(),
      copyrightStatus: (json['copyrightStatus'] ?? 'original').toString(),
      reviewStatus: (json['reviewStatus'] ?? 'approved').toString(),
      isPublished: json['isPublished'] != false,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'exam': exam,
    'level': level,
    'fieldId': fieldId,
    'category': category,
    'type': type,
    'prompt': prompt,
    'furigana': furigana,
    'passage': passage,
    'translations': translations,
    'explanations': explanations,
    'options': options.map((o) => o.toJson()).toList(),
    'correctAnswers': correctAnswers,
    'audioAsset': audioAsset,
    'imageAsset': imageAsset,
    'tags': tags,
    'subcategory': subcategory,
    'difficulty': difficulty,
    'estimatedTime': estimatedTime,
    'sourceType': sourceType,
    'sourceReference': sourceReference,
    'copyrightStatus': copyrightStatus,
    'reviewStatus': reviewStatus,
    'isPublished': isPublished,
    'version': version,
  };
}

class QuestionOption {
  const QuestionOption({required this.id, required this.text});
  final String id, text;
  factory QuestionOption.fromJson(Map<String, dynamic> json) =>
      QuestionOption(id: json['id'].toString(), text: json['text'].toString());
  Map<String, dynamic> toJson() => {'id': id, 'text': text};
}

const supportedQuestionTypes = <String>{
  'single',
  'multiple',
  'fill',
  'ordering',
  'matching',
  'reading',
  'image',
  'audio',
  'audioImage',
  'conversation',
  'timed',
  'trueFalse',
  'kanji',
  'vocabulary',
  'grammar',
  'correction',
};

/// This returns raw practice correctness, never an official scaled exam score.
bool scoreAnswer(StudyQuestion question, List<String> answer) {
  if (answer.isEmpty || answer.any((e) => e.trim().isEmpty)) return false;
  if (question.type == 'fill') {
    if (answer.length != 1) return false;
    String normalize(String v) =>
        v.trim().toLowerCase().replaceAll(RegExp(r'[\s\u3000]+'), ' ');
    return question.correctAnswers.any(
      (v) => normalize(v) == normalize(answer[0]),
    );
  }
  if (question.type == 'multiple') {
    if (answer.toSet().length != answer.length) return false;
    return answer.length == question.correctAnswers.length &&
        answer.toSet().containsAll(question.correctAnswers);
  }
  return answer.length == question.correctAnswers.length &&
      List.generate(
        answer.length,
        (i) => answer[i] == question.correctAnswers[i],
      ).every((v) => v);
}

class PackageManifest {
  const PackageManifest({
    required this.id,
    required this.title,
    required this.exam,
    this.level = '',
    this.category = '',
    required this.version,
    required this.filePath,
    required this.fileSize,
    required this.checksum,
    required this.questionCount,
    this.published = true,
  });
  final String id, title, exam, level, category, filePath, checksum;
  final int version, fileSize, questionCount;
  final bool published;
  factory PackageManifest.fromJson(Map<String, dynamic> j) => PackageManifest(
    id: (j['id'] ?? j['packageId'] ?? '').toString(),
    title: (j['title'] ?? '').toString(),
    exam: (j['exam'] ?? '').toString(),
    level: (j['level'] ?? '').toString(),
    category: (j['category'] ?? '').toString(),
    version: (j['version'] as num?)?.toInt() ?? 0,
    filePath: (j['filePath'] ?? '').toString(),
    fileSize: (j['fileSize'] as num?)?.toInt() ?? 0,
    checksum: (j['checksum'] ?? '').toString(),
    questionCount: (j['questionCount'] as num?)?.toInt() ?? 0,
    published: (j['published'] ?? j['isPublished']) == true,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'exam': exam,
    'level': level,
    'category': category,
    'version': version,
    'filePath': filePath,
    'fileSize': fileSize,
    'checksum': checksum,
    'questionCount': questionCount,
    'published': published,
    'isPublished': published,
  };
}

class InstalledPackage {
  const InstalledPackage({required this.manifest, required this.downloadedAt});
  final PackageManifest manifest;
  final DateTime downloadedAt;
}

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.title,
    required this.exam,
    this.level = '',
    required this.startedAt,
    required this.durationSeconds,
    required this.total,
    required this.correct,
    this.skipped = 0,
    this.answers = const {},
    this.optionOrder = const {},
    this.questionIds = const [],
  });
  final String id, title, exam, level;
  final DateTime startedAt;
  final int durationSeconds, total, correct, skipped;
  final Map<String, List<String>> answers;

  /// Stable choice IDs retain the shuffled presentation seen by the learner.
  final Map<String, List<String>> optionOrder;
  final List<String> questionIds;
  double get accuracy => total == 0 ? 0 : correct / total;
  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
    id: j['id'].toString(),
    title: j['title'].toString(),
    exam: j['exam'].toString(),
    level: (j['level'] ?? '').toString(),
    startedAt: DateTime.parse(j['startedAt'].toString()),
    durationSeconds: (j['durationSeconds'] as num).toInt(),
    total: (j['total'] as num).toInt(),
    correct: (j['correct'] as num).toInt(),
    skipped: (j['skipped'] as num?)?.toInt() ?? 0,
    answers: ((j['answers'] ?? {}) as Map).map(
      (k, v) =>
          MapEntry(k.toString(), (v as List).map((e) => e.toString()).toList()),
    ),
    optionOrder: ((j['optionOrder'] ?? {}) as Map).map(
      (k, v) =>
          MapEntry(k.toString(), (v as List).map((e) => e.toString()).toList()),
    ),
    questionIds: ((j['questionIds'] ?? []) as List)
        .map((e) => e.toString())
        .toList(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'exam': exam,
    'level': level,
    'startedAt': startedAt.toIso8601String(),
    'durationSeconds': durationSeconds,
    'total': total,
    'correct': correct,
    'skipped': skipped,
    'answers': answers,
    'optionOrder': optionOrder,
    'questionIds': questionIds,
  };
}

class StudyStats {
  const StudyStats({
    this.total = 0,
    this.correct = 0,
    this.today = 0,
    this.streak = 0,
    this.xp = 0,
    this.minutes = 0,
    this.accuracy = 0,
    this.categoryAccuracy = const {},
    this.history = const [],
  });
  final int total, correct, today, streak, xp, minutes;

  /// Accuracy values use a 0–1 range.
  final double accuracy;
  final Map<String, double> categoryAccuracy;
  final List<HistoryEntry> history;
}

String encodeJson(Object value) => jsonEncode(value);
