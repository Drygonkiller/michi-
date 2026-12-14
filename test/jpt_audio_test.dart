import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/features/jpt/jpt_audio_controller.dart';

import 'support/jpt_fakes.dart';

void main() {
  test('play, pause and resume retain the current audio position', () async {
    final backend = FakeJptAudioBackend();
    final controller = JptAudioController(backend: backend);
    await controller.toggle('https://example.invalid/one.mp3');
    expect(controller.phase, JptAudioPhase.playing);
    await controller.toggle('https://example.invalid/one.mp3');
    expect(controller.phase, JptAudioPhase.paused);
    expect(backend.position, const Duration(seconds: 3));
    await controller.toggle('https://example.invalid/one.mp3');
    expect(controller.phase, JptAudioPhase.playing);
    expect(backend.position, const Duration(seconds: 3));
    expect(backend.loadedUrls, hasLength(1));
    expect(backend.rewinds, 0);
    expect(backend.plays, 2);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test('a new audio source stops the previous source before loading', () async {
    final backend = FakeJptAudioBackend();
    final controller = JptAudioController(backend: backend);
    await controller.toggle('https://example.invalid/one.mp3');
    await controller.toggle('https://example.invalid/two.mp3');
    expect(backend.calls, [
      'stop',
      'load:https://example.invalid/one.mp3',
      'play',
      'stop',
      'load:https://example.invalid/two.mp3',
      'play',
    ]);
    expect(controller.currentUrl, 'https://example.invalid/two.mp3');
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test('stopping during loading prevents delayed playback', () async {
    final backend = FakeJptAudioBackend()..loadGate = Completer<void>();
    final controller = JptAudioController(backend: backend);
    final loading = controller.toggle('https://example.invalid/one.mp3');
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase, JptAudioPhase.loading);
    await controller.stop();
    backend.loadGate!.complete();
    await loading;
    expect(controller.phase, JptAudioPhase.idle);
    expect(controller.currentUrl, isNull);
    expect(backend.plays, 0);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  });

  test(
    'broken and missing audio stay safe and broken audio can retry',
    () async {
      final backend = FakeJptAudioBackend()..failLoad = true;
      final controller = JptAudioController(backend: backend);
      await controller.toggle(null);
      expect(controller.phase, JptAudioPhase.idle);
      expect(backend.loadedUrls, isEmpty);
      await controller.toggle('https://example.invalid/broken.mp3');
      expect(controller.phase, JptAudioPhase.error);
      expect(controller.error, isNotEmpty);
      backend.failLoad = false;
      await controller.toggle('https://example.invalid/broken.mp3');
      expect(controller.phase, JptAudioPhase.playing);
      await controller.stop();
      expect(controller.phase, JptAudioPhase.idle);
      controller.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(backend.disposals, 1);
    },
  );

  test(
    'completed audio rewinds only when replay is explicitly requested',
    () async {
      final backend = FakeJptAudioBackend();
      final controller = JptAudioController(backend: backend);
      await controller.toggle('https://example.invalid/one.mp3');
      backend.emit(const JptAudioEvent(completed: true));
      expect(controller.phase, JptAudioPhase.completed);
      await controller.toggle('https://example.invalid/one.mp3');
      expect(backend.rewinds, 1);
      expect(controller.phase, JptAudioPhase.playing);
      controller.dispose();
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('asynchronous playback failure becomes a recoverable error', () async {
    final backend = FakeJptAudioBackend()..failPlay = true;
    final controller = JptAudioController(backend: backend);
    await controller.toggle('https://example.invalid/one.mp3');
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase, JptAudioPhase.error);
    backend.failPlay = false;
    await controller.toggle('https://example.invalid/one.mp3');
    expect(controller.phase, JptAudioPhase.playing);
    controller.dispose();
    await Future<void>.delayed(Duration.zero);
  });
}
