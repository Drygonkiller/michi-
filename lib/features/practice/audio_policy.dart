import '../../core/models.dart';

/// Recorded dialogue can be authored as conversation, reading, or another
/// question type. Its transcript follows the same reveal rule as audio items.
bool shouldShowQuestionPassage(
  StudyQuestion question, {
  required bool revealed,
}) =>
    question.passage.isNotEmpty &&
    (revealed ||
        ((question.audioAsset?.trim().isEmpty ?? true) &&
            !{'audio', 'audioImage'}.contains(question.type)));

/// Playback permission belongs to the saved exam session, so rebuilding a
/// question widget cannot grant another playback. This tracks permission only;
/// it makes no claim that a device successfully played or heard a recording.
class ExamAudioLedger {
  ExamAudioLedger([Iterable<String> playedIds = const []])
    : _played = playedIds.where((id) => id.isNotEmpty).toSet();

  factory ExamAudioLedger.fromSession(Map<String, dynamic> session) {
    final saved = session['audioPlayed'];
    return ExamAudioLedger(
      saved is List ? saved.whereType<String>() : const [],
    );
  }

  final Set<String> _played;

  bool hasPlayed(String questionId) => _played.contains(questionId);

  /// Reserve before persisting the session and starting device playback.
  /// A duplicate reservation cannot pass while the first save is awaiting I/O.
  bool reservePlayback(String questionId) {
    if (questionId.trim().isEmpty) {
      throw ArgumentError.value(questionId, 'questionId', 'Must not be empty');
    }
    return _played.add(questionId);
  }

  /// Use only if saving the reservation failed and playback never started.
  void releaseUnstartedReservation(String questionId) {
    _played.remove(questionId);
  }

  List<String> get playedIds => List.unmodifiable(_played);
}
