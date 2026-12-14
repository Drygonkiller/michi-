import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models.dart';
import '../../core/study_repository.dart';

/// A real question-library track, independent of the learner's current focus.
class QuestionSetTrack {
  const QuestionSetTrack({
    required this.exam,
    this.level = '',
    this.fieldId = '',
  });

  final String exam, level, fieldId;

  String get key => [exam, level, fieldId].map(Uri.encodeComponent).join('/');

  bool contains(StudyQuestion question) =>
      question.exam == exam &&
      (!{'jlpt', 'jpt'}.contains(exam) || question.level == level) &&
      (exam != 'ssw' || question.fieldId == fieldId);
}

class QuestionSet {
  QuestionSet({
    required this.track,
    required this.number,
    required List<StudyQuestion> questions,
  }) : questions = List.unmodifiable(questions),
       fingerprint = sha256
           .convert(
             utf8.encode(jsonEncode(questions.map((q) => q.toJson()).toList())),
           )
           .toString();

  final QuestionSetTrack track;
  final int number;
  final List<StudyQuestion> questions;
  final String fingerprint;

  List<String> get questionIds =>
      questions.map((question) => question.id).toList();
  String get storageKey => 'michi.question-set.v1/${track.key}/$number';
}

/// Divide the actual track into distinct, balanced sets. Sorting stable IDs
/// makes each set reproducible; there are no repeated or invented questions.
List<QuestionSet> buildQuestionSets(
  QuestionSetTrack track,
  List<StudyQuestion> questions, {
  int maximumSets = 10,
}) {
  if (maximumSets < 1 || maximumSets > 10) {
    throw ArgumentError.value(maximumSets, 'maximumSets', 'Must be 1–10');
  }
  if (questions.any((question) => !track.contains(question)) ||
      questions.map((question) => question.id).toSet().length !=
          questions.length) {
    throw ArgumentError(
      'Question sets require unique questions from one track.',
    );
  }
  final sorted = [...questions]..sort((a, b) => a.id.compareTo(b.id));
  final count = min(maximumSets, sorted.length);
  return [
    for (var index = 0; index < count; index++)
      QuestionSet(
        track: track,
        number: index + 1,
        questions: sorted.sublist(
          index * sorted.length ~/ count,
          (index + 1) * sorted.length ~/ count,
        ),
      ),
  ];
}

/// Preparing a set uses the existing validated SQLite question library and
/// bounded media cache. Its local ready marker never changes study progress.
class QuestionSetLibrary {
  const QuestionSetLibrary({
    required this.repository,
    required this.preferences,
    required this.requireOnline,
    required this.loadMedia,
  });

  final StudyRepository repository;
  final SharedPreferences preferences;
  final Future<bool> Function() requireOnline;
  final Future<void> Function(String path) loadMedia;

  Future<List<QuestionSet>> load(QuestionSetTrack track) async {
    final questions = <StudyQuestion>[];
    for (var offset = 0; ; offset += 500) {
      final page = await repository.questions(
        exam: track.exam,
        level: track.level.isEmpty ? null : track.level,
        fieldId: track.exam == 'ssw' ? track.fieldId : null,
        limit: 500,
        offset: offset,
      );
      questions.addAll(page.where(track.contains));
      if (page.length < 500) break;
    }
    return buildQuestionSets(track, questions);
  }

  bool isDownloaded(QuestionSet set) {
    final raw = preferences.getString(set.storageKey);
    if (raw == null) return false;
    try {
      final saved = jsonDecode(raw);
      return saved is Map && saved['fingerprint'] == set.fingerprint;
    } catch (_) {
      return false;
    }
  }

  Future<void> download(QuestionSet set) async {
    if (!await requireOnline()) {
      throw StateError(
        'Connect to the internet to download this question set.',
      );
    }
    final current = <StudyQuestion>[];
    for (final id in set.questionIds) {
      final question = await repository.question(id);
      if (question == null || !set.track.contains(question)) {
        throw StateError(
          'This question set changed. Refresh the question sets.',
        );
      }
      current.add(question);
    }
    final verified = QuestionSet(
      track: set.track,
      number: set.number,
      questions: current,
    );
    if (verified.fingerprint != set.fingerprint) {
      throw StateError('This question set changed. Refresh the question sets.');
    }
    final media = <String>{
      for (final question in current) ...[
        if (question.imageAsset?.isNotEmpty == true) question.imageAsset!,
        if (question.audioAsset?.isNotEmpty == true) question.audioAsset!,
      ],
    };
    for (final path in media) {
      await loadMedia(path);
    }
    if (!await preferences.setString(
      set.storageKey,
      jsonEncode({
        'fingerprint': set.fingerprint,
        'questionIds': set.questionIds,
        'downloadedAt': DateTime.now().toUtc().toIso8601String(),
      }),
    )) {
      throw StateError('The download could not be saved. Please try again.');
    }
  }
}
