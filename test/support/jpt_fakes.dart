import 'dart:async';

import 'package:michi/features/jpt/jpt_audio_controller.dart';
import 'package:michi/features/jpt/jpt_models.dart';
import 'package:michi/features/jpt/jpt_repository.dart';

class FakeJptAudioBackend implements JptAudioBackend {
  final StreamController<JptAudioEvent> _events =
      StreamController<JptAudioEvent>.broadcast(sync: true);
  final List<String> calls = [];
  final List<String> loadedUrls = [];
  bool failLoad = false, failPlay = false;
  int plays = 0, pauses = 0, stops = 0, rewinds = 0, disposals = 0;
  Duration position = Duration.zero;
  Completer<void>? loadGate;

  @override
  Stream<JptAudioEvent> get events => _events.stream;

  @override
  Future<void> load(String url) async {
    calls.add('load:$url');
    loadedUrls.add(url);
    if (loadGate != null) await loadGate!.future;
    if (failLoad) throw StateError('Unavailable audio');
    position = Duration.zero;
  }

  @override
  Future<void> play() async {
    calls.add('play');
    plays++;
    if (failPlay) throw StateError('Playback failed');
    emit(const JptAudioEvent(playing: true));
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    pauses++;
    position = const Duration(seconds: 3);
    emit(const JptAudioEvent());
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    stops++;
    emit(const JptAudioEvent());
  }

  @override
  Future<void> rewind() async {
    calls.add('rewind');
    rewinds++;
    position = Duration.zero;
  }

  void emit(JptAudioEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<void> dispose() async {
    disposals++;
    await _events.close();
  }
}

class FakeJptRepository implements JptRepository {
  FakeJptRepository({List<JptQuestion>? questions, List<JptLevel>? levels})
    : questions = questions ?? [jptQuestion('one')],
      levels = levels ?? jptLevels();

  List<JptQuestion> questions;
  List<JptLevel> levels;
  bool failLevels = false, failQuestions = false, failMedia = false;
  int levelLoads = 0, questionLoads = 0;
  final List<String> mediaRequests = [];

  @override
  Future<List<JptLevel>> loadLevels() async {
    levelLoads++;
    if (failLevels) throw const JptLoadException('No internet connection');
    return levels;
  }

  @override
  Future<List<JptQuestion>> loadQuestions(String level) async {
    questionLoads++;
    if (failQuestions) throw const JptLoadException('No internet connection');
    return questions.where((q) => q.level == level && q.isActive).toList();
  }

  @override
  Future<String> resolveMediaUrl(String path) async {
    mediaRequests.add(path);
    if (failMedia) throw const JptLoadException('Missing media');
    return 'https://example.invalid$path';
  }
}

List<JptLevel> jptLevels() => List.generate(5, (index) {
  final level = 'N${index + 1}';
  return JptLevel(
    level: level,
    title: 'JPT $level',
    order: index + 1,
    marksPerQuestion: JptConfig.marksForLevel(level),
    questionCount: index < 3 ? 0 : 15,
    isComingSoon: index < 3,
  );
});

JptQuestion jptQuestion(
  String id, {
  String level = 'N5',
  int number = 1,
  int correctIndex = 2,
  bool media = false,
}) => JptQuestion(
  id: id,
  level: level,
  hasStar: level == 'N5',
  sourceTest: 'original-widget-$level',
  sourceQuestionNo: number,
  questionType: media ? 'imageAudio' : 'grammar',
  promptText: 'Choose for $id.',
  options: List.generate(4, (index) => '$id answer $index'),
  correctIndex: correctIndex,
  imagePath: media ? '/jpt/$level/images/$id.png' : null,
  audioPath: media ? '/jpt/$level/audio/$id.mp3' : null,
  explanation: {
    'en': 'Explanation for $id.',
    'ne': '$id को व्याख्या।',
    'ja': '$id の解説。',
  },
);
