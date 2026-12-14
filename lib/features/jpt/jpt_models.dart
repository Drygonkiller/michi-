import 'dart:math';

/// The shared policy for every JPT quiz, including media questions.
abstract final class JptConfig {
  static const levels = ['N1', 'N2', 'N3', 'N4', 'N5'];
  static const marksPerQuestion = {'N5': 2, 'N4': 3};
  static const normalSpacing = [3, 4];
  static const revealOptionsAfterAudio = false;

  static void validateLevel(String level) {
    if (!levels.contains(level)) {
      throw JptValidationException('Unsupported JPT level: $level.');
    }
  }

  /// N4/N5 share one fixed policy. Future levels can declare their marks in
  /// Firestore metadata without requiring another app release.
  static int marksForLevel(String level, {int? configuredMarks}) {
    validateLevel(level);
    if (configuredMarks != null && configuredMarks < 0) {
      throw const JptValidationException('JPT marks cannot be negative.');
    }
    final fixedMarks = marksPerQuestion[level];
    if (fixedMarks != null &&
        configuredMarks != null &&
        fixedMarks != configuredMarks) {
      throw JptValidationException('The marks for $level are invalid.');
    }
    return fixedMarks ?? configuredMarks ?? 0;
  }

  static int marksForAnswer(
    JptQuestion question,
    int selectedIndex, {
    int? configuredMarks,
  }) {
    question.validate();
    if (selectedIndex < 0 || selectedIndex >= question.options.length) {
      throw const JptValidationException('The selected option is invalid.');
    }
    final marks = marksForLevel(
      question.level,
      configuredMarks: configuredMarks,
    );
    if (marks <= 0) {
      throw const JptValidationException(
        'This JPT level has no scoring policy.',
      );
    }
    return selectedIndex == question.correctIndex ? marks : 0;
  }
}

class JptValidationException implements Exception {
  const JptValidationException(this.message);
  final String message;

  @override
  String toString() => message;
}

class JptLevel {
  const JptLevel({
    required this.level,
    required this.title,
    required this.order,
    required this.marksPerQuestion,
    required this.questionCount,
    required this.isComingSoon,
    this.isActive = true,
  });

  final String level, title;
  final int order, marksPerQuestion, questionCount;
  final bool isComingSoon, isActive;

  bool get isAvailable => isActive && !isComingSoon && questionCount > 0;

  factory JptLevel.fromJson(Map<String, dynamic> json, {String? id}) {
    final value = JptLevel(
      level: _documentId(json, id, field: 'level'),
      title: _string(json, 'title'),
      order: _integer(json, 'order'),
      marksPerQuestion: _integer(json, 'marksPerQuestion'),
      questionCount: _integer(json, 'questionCount'),
      isComingSoon: _boolean(json, 'isComingSoon'),
      isActive: _boolean(json, 'isActive', fallback: true),
    );
    value.validate();
    return value;
  }

  void validate() {
    JptConfig.validateLevel(level);
    if (title.trim().isEmpty || order < 0 || questionCount < 0) {
      throw const JptValidationException('JPT level metadata is invalid.');
    }
    JptConfig.marksForLevel(level, configuredMarks: marksPerQuestion);
    if (isAvailable && marksPerQuestion == 0) {
      throw const JptValidationException(
        'An available JPT level must award positive marks.',
      );
    }
  }

  Map<String, dynamic> toJson() => {
    'level': level,
    'title': title,
    'order': order,
    'marksPerQuestion': marksPerQuestion,
    'questionCount': questionCount,
    'isComingSoon': isComingSoon,
    'isActive': isActive,
  };
}

class JptQuestion {
  const JptQuestion({
    required this.id,
    this.exam = 'JPT',
    required this.level,
    required this.hasStar,
    required this.sourceTest,
    required this.sourceQuestionNo,
    this.questionType = 'normal',
    this.category,
    this.marksPerQuestion,
    this.promptText,
    required this.options,
    required this.correctIndex,
    this.imagePath,
    this.audioPath,
    this.explanation = const {},
    this.isActive = true,
    this.sourceType = 'original',
    this.rightsStatus = 'original',
  });

  static const questionTypes = {
    'normal',
    'imageAudio',
    'listening',
    // Existing Firestore questions used a category as the question type.
    'reading',
    'grammar',
  };
  static const categories = {'reading', 'grammar', 'listening', 'vocabulary'};

  final String id, exam, level, sourceTest, questionType;
  final bool hasStar, isActive;
  final int sourceQuestionNo, correctIndex;
  final int? marksPerQuestion;
  final String? category, promptText, imagePath, audioPath;
  final List<String> options;
  final Map<String, String> explanation;
  final String sourceType, rightsStatus;

  bool get hasImage => imagePath?.trim().isNotEmpty ?? false;
  bool get hasAudio => audioPath?.trim().isNotEmpty ?? false;
  bool get hasImageAndAudio => hasImage && hasAudio;
  String get studyCategory =>
      category ??
      switch (questionType) {
        'reading' || 'grammar' => questionType,
        'listening' || 'imageAudio' => 'listening',
        _ => 'vocabulary',
      };

  String explanationFor(String languageCode) =>
      explanation[languageCode] ??
      explanation[languageCode.split(RegExp('[-_]')).first] ??
      explanation['en'] ??
      explanation['ja'] ??
      '';

  factory JptQuestion.fromJson(Map<String, dynamic> json, {String? id}) {
    final rawOptions = json['options'];
    if (rawOptions is! List || rawOptions.any((value) => value is! String)) {
      throw const JptValidationException('JPT options must be strings.');
    }
    final rawExplanation = json['explanation'];
    if (rawExplanation != null &&
        (rawExplanation is! Map ||
            rawExplanation.entries.any(
              (entry) => entry.key is! String || entry.value is! String,
            ))) {
      throw const JptValidationException('JPT explanations are invalid.');
    }
    final value = JptQuestion(
      id: _documentId(json, id),
      exam: _string(json, 'exam'),
      level: _string(json, 'level'),
      hasStar: _boolean(json, 'hasStar'),
      sourceTest: _string(json, 'sourceTest'),
      sourceQuestionNo: _integer(json, 'sourceQuestionNo'),
      questionType: _string(json, 'questionType', fallback: 'normal'),
      category: _nullableString(json, 'category'),
      marksPerQuestion: json['marksPerQuestion'] == null
          ? null
          : _integer(json, 'marksPerQuestion'),
      promptText: _nullableString(json, 'promptText'),
      options: List<String>.unmodifiable(rawOptions.cast<String>()),
      correctIndex: _integer(json, 'correctIndex'),
      imagePath: _nullableString(json, 'imagePath'),
      audioPath: _nullableString(json, 'audioPath'),
      explanation: rawExplanation == null
          ? const {}
          : Map<String, String>.unmodifiable(
              Map<String, String>.from(rawExplanation as Map),
            ),
      isActive: _boolean(json, 'isActive', fallback: true),
      sourceType: _string(json, 'sourceType', fallback: 'original'),
      rightsStatus: _string(json, 'rightsStatus', fallback: 'original'),
    );
    value.validate();
    return value;
  }

  void validate() {
    JptConfig.validateLevel(level);
    if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,159}$').hasMatch(id) ||
        exam != 'JPT' ||
        sourceTest.trim().isEmpty ||
        sourceQuestionNo <= 0) {
      throw const JptValidationException('JPT question identity is invalid.');
    }
    if (level == 'N4' || level == 'N5') {
      if (hasStar != (level == 'N5')) {
        throw JptValidationException(
          'Star marking and level disagree for question $id.',
        );
      }
    } else if (sourceTest.toLowerCase().contains('elementary')) {
      throw const JptValidationException(
        'Elementary questions must be classified as N4 or N5.',
      );
    }
    if (!questionTypes.contains(questionType)) {
      throw const JptValidationException('Unsupported JPT question type.');
    }
    final category = this.category;
    if (category != null && !categories.contains(category)) {
      throw const JptValidationException('Unsupported JPT question category.');
    }
    final questionMarks = marksPerQuestion;
    if (questionMarks != null) {
      if (questionMarks <= 0) {
        throw const JptValidationException(
          'JPT question marks must be positive.',
        );
      }
      JptConfig.marksForLevel(level, configuredMarks: questionMarks);
    }
    if (options.length != 4 || options.any((value) => value.trim().isEmpty)) {
      throw const JptValidationException(
        'JPT questions need exactly four non-empty options.',
      );
    }
    if (options.map((value) => value.trim()).toSet().length != options.length) {
      throw const JptValidationException('JPT options must be distinct.');
    }
    if (correctIndex < 0 || correctIndex >= options.length) {
      throw const JptValidationException('JPT correctIndex must be 0 to 3.');
    }
    if ((promptText?.trim().isEmpty ?? true) && !hasImage && !hasAudio) {
      throw const JptValidationException('The JPT question has no content.');
    }
    if (questionType == 'imageAudio' && !hasImageAndAudio) {
      throw const JptValidationException(
        'An imageAudio question needs an image and audio path.',
      );
    }
    for (final mediaPath in [imagePath, audioPath]) {
      if (mediaPath != null && mediaPath.trim().isEmpty) {
        throw const JptValidationException('Media paths cannot be empty.');
      }
    }
    if (sourceType.trim().isEmpty ||
        !const {'original', 'licensed'}.contains(rightsStatus)) {
      throw const JptValidationException(
        'Question content rights are invalid.',
      );
    }
    if (sourceType != 'original' && rightsStatus == 'original') {
      throw const JptValidationException(
        'Non-original questions require a licensed rights status.',
      );
    }
  }

  /// Preserve the correct answer while varying its displayed position.
  JptQuestion shuffledOptions({Random? random}) {
    validate();
    final indices = List<int>.generate(options.length, (index) => index)
      ..shuffle(random ?? Random());
    return JptQuestion(
      id: id,
      exam: exam,
      level: level,
      hasStar: hasStar,
      sourceTest: sourceTest,
      sourceQuestionNo: sourceQuestionNo,
      questionType: questionType,
      category: category,
      marksPerQuestion: marksPerQuestion,
      promptText: promptText,
      options: List<String>.unmodifiable(
        indices.map((index) => options[index]),
      ),
      correctIndex: indices.indexOf(correctIndex),
      imagePath: imagePath,
      audioPath: audioPath,
      explanation: explanation,
      isActive: isActive,
      sourceType: sourceType,
      rightsStatus: rightsStatus,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'exam': exam,
    'level': level,
    'hasStar': hasStar,
    'sourceTest': sourceTest,
    'sourceQuestionNo': sourceQuestionNo,
    'questionType': questionType,
    if (category != null) 'category': category,
    if (marksPerQuestion != null) 'marksPerQuestion': marksPerQuestion,
    'promptText': promptText,
    'options': options,
    'correctIndex': correctIndex,
    'imagePath': imagePath,
    'audioPath': audioPath,
    'explanation': explanation,
    'isActive': isActive,
    'sourceType': sourceType,
    'rightsStatus': rightsStatus,
  };
}

/// Validate the full import/quiz batch, including stable source identities.
void validateJptQuestions(Iterable<JptQuestion> questions, {String? level}) {
  if (level != null) JptConfig.validateLevel(level);
  final ids = <String>{};
  final sources = <(String, int)>{};
  for (final question in questions) {
    question.validate();
    if (level != null && question.level != level) {
      throw const JptValidationException(
        'JPT question levels cannot be mixed.',
      );
    }
    if (!ids.add(question.id)) {
      throw JptValidationException(
        'Duplicate JPT question ID: ${question.id}.',
      );
    }
    if (!sources.add((question.sourceTest, question.sourceQuestionNo))) {
      throw const JptValidationException('Duplicate JPT source question.');
    }
  }
}

class JptQuizScore {
  const JptQuizScore({
    required this.level,
    required this.marksScored,
    required this.totalPossible,
    required this.correct,
    required this.total,
    required this.answered,
    this.marksPerQuestion = 0,
  });

  final String level;
  final int marksScored,
      totalPossible,
      correct,
      total,
      answered,
      marksPerQuestion;

  double get percentage =>
      totalPossible == 0 ? 0 : marksScored / totalPossible * 100;

  factory JptQuizScore.fromAnswers({
    required String level,
    required List<JptQuestion> questions,
    required Map<String, int> answers,
    int? configuredMarks,
  }) {
    validateJptQuestions(questions, level: level);
    final marksPerQuestion = JptConfig.marksForLevel(
      level,
      configuredMarks: configuredMarks,
    );
    if (questions.isNotEmpty && marksPerQuestion == 0) {
      throw const JptValidationException(
        'This JPT level has no scoring policy.',
      );
    }
    final byId = {for (final question in questions) question.id: question};
    var marks = 0;
    var correct = 0;
    for (final entry in answers.entries) {
      final question = byId[entry.key];
      if (question == null) {
        throw const JptValidationException(
          'Answer refers to an unknown question.',
        );
      }
      marks += JptConfig.marksForAnswer(
        question,
        entry.value,
        configuredMarks: marksPerQuestion,
      );
      if (entry.value == question.correctIndex) correct++;
    }
    return JptQuizScore(
      level: level,
      marksScored: marks,
      totalPossible: questions.length * marksPerQuestion,
      correct: correct,
      total: questions.length,
      answered: answers.length,
      marksPerQuestion: marksPerQuestion,
    );
  }
}

String _string(Map<String, dynamic> json, String key, {String? fallback}) {
  final value = json[key] ?? fallback;
  if (value is! String) {
    throw JptValidationException('JPT $key must be a string.');
  }
  return value;
}

String? _nullableString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value != null && value is! String) {
    throw JptValidationException('JPT $key must be a string or null.');
  }
  return value as String?;
}

int _integer(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num || !value.isFinite || value.toInt() != value) {
    throw JptValidationException('JPT $key must be an integer.');
  }
  return value.toInt();
}

bool _boolean(Map<String, dynamic> json, String key, {bool? fallback}) {
  final value = json[key] ?? fallback;
  if (value is! bool) {
    throw JptValidationException('JPT $key must be a boolean.');
  }
  return value;
}

String _documentId(
  Map<String, dynamic> json,
  String? documentId, {
  String field = 'id',
}) {
  final value = _string(json, field, fallback: documentId);
  if (documentId != null && value != documentId) {
    throw JptValidationException('JPT $field does not match its document ID.');
  }
  return value;
}
