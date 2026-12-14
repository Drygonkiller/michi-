import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/models.dart';
import 'package:michi/features/practice/audio_policy.dart';

StudyQuestion question(
  String type, {
  String? audio,
  String passage = 'Recording transcript.',
}) => StudyQuestion(
  id: 'audio-policy-$type',
  exam: 'jlpt',
  level: 'N5',
  category: 'Listening',
  type: type,
  prompt: 'Listen and answer.',
  passage: passage,
  audioAsset: audio,
  options: const [
    QuestionOption(id: 'a', text: 'Correct answer'),
    QuestionOption(id: 'b', text: 'Another answer'),
  ],
  correctAnswers: const ['a'],
  explanations: const {'en': 'Original explanation.'},
);

void main() {
  test(
    'a recording hides its transcript before review for every authored type',
    () {
      for (final type in [
        'audio',
        'audioImage',
        'conversation',
        'reading',
        'single',
      ]) {
        final q = question(type, audio: 'media/original-recording.wav');
        expect(
          shouldShowQuestionPassage(q, revealed: false),
          isFalse,
          reason: type,
        );
        expect(
          shouldShowQuestionPassage(q, revealed: true),
          isTrue,
          reason: type,
        );
      }
    },
  );

  test(
    'transcript-only reading stays visible and empty passages stay absent',
    () {
      expect(
        shouldShowQuestionPassage(question('reading'), revealed: false),
        isTrue,
      );
      expect(
        shouldShowQuestionPassage(question('conversation'), revealed: false),
        isTrue,
      );
      expect(
        shouldShowQuestionPassage(question('audio'), revealed: false),
        isFalse,
      );
      expect(
        shouldShowQuestionPassage(question('audioImage'), revealed: false),
        isFalse,
      );
      expect(
        shouldShowQuestionPassage(
          question('reading', passage: ''),
          revealed: true,
        ),
        isFalse,
      );
    },
  );

  test(
    'playback permission remains consumed after navigation and JSON resume',
    () {
      final ledger = ExamAudioLedger();
      expect(ledger.reservePlayback('listening-1'), isTrue);
      expect(ledger.reservePlayback('listening-1'), isFalse);
      expect(ledger.reservePlayback('listening-2'), isTrue);
      final saved = jsonDecode(
        jsonEncode({'audioPlayed': ledger.playedIds}),
      ) as Map<String, dynamic>;
      final resumed = ExamAudioLedger.fromSession(saved);
      expect(resumed.hasPlayed('listening-1'), isTrue);
      expect(resumed.reservePlayback('listening-1'), isFalse);
      expect(resumed.reservePlayback('listening-2'), isFalse);
      expect(resumed.reservePlayback('listening-3'), isTrue);
      expect(resumed.playedIds.toSet(), {
        'listening-1',
        'listening-2',
        'listening-3',
      });
    },
  );

  test('legacy sessions start empty and a failed save can release an unstarted reservation', () {
    final ledger = ExamAudioLedger.fromSession({});
    expect(ledger.playedIds, isEmpty);
    expect(ledger.reservePlayback('listening-1'), isTrue);
    ledger.releaseUnstartedReservation('listening-1');
    expect(ledger.hasPlayed('listening-1'), isFalse);
    expect(ledger.reservePlayback('listening-1'), isTrue);
    expect(ledger.reservePlayback('listening-1'), isFalse);
    expect(() => ledger.reservePlayback(' '), throwsArgumentError);
  });
}
