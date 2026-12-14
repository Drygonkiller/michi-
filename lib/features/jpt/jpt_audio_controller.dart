import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

enum JptAudioPhase { idle, loading, playing, paused, completed, error }

class JptAudioEvent {
  const JptAudioEvent({
    this.playing = false,
    this.loading = false,
    this.completed = false,
    this.error,
  });

  final bool playing, loading, completed;
  final String? error;
}

/// The player boundary keeps widget and lifecycle tests independent of plugins.
abstract interface class JptAudioBackend {
  Stream<JptAudioEvent> get events;
  Future<void> load(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> rewind();
  Future<void> dispose();
}

class JustAudioJptBackend implements JptAudioBackend {
  JustAudioJptBackend() {
    _stateSubscription = _player.playerStateStream.listen((state) {
      if (_events.isClosed) return;
      _events.add(
        JptAudioEvent(
          playing: state.playing,
          loading:
              state.processingState == ProcessingState.loading ||
              state.processingState == ProcessingState.buffering,
          completed: state.processingState == ProcessingState.completed,
        ),
      );
    });
    _errorSubscription = _player.playbackEventStream.listen(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (!_events.isClosed) {
          _events.add(const JptAudioEvent(error: 'Audio could not be played.'));
        }
      },
    );
  }

  final AudioPlayer _player = AudioPlayer();
  final StreamController<JptAudioEvent> _events =
      StreamController<JptAudioEvent>.broadcast();
  late final StreamSubscription<PlayerState> _stateSubscription;
  late final StreamSubscription<PlaybackEvent> _errorSubscription;

  @override
  Stream<JptAudioEvent> get events => _events.stream;
  @override
  Future<void> load(String url) async {
    await _player.setUrl(url);
  }

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> rewind() => _player.seek(Duration.zero);
  @override
  Future<void> dispose() async {
    await Future.wait<void>([
      _stateSubscription.cancel(),
      _errorSubscription.cancel(),
      _player.dispose(),
    ]);
    await _events.close();
  }
}

/// One controller owns one player for the entire quiz. Pause never seeks.
class JptAudioController extends ChangeNotifier {
  JptAudioController({JptAudioBackend? backend})
    : _backend = backend ?? JustAudioJptBackend() {
    _subscription = _backend.events.listen(_handleEvent);
  }

  final JptAudioBackend _backend;
  late final StreamSubscription<JptAudioEvent> _subscription;
  JptAudioPhase _phase = JptAudioPhase.idle;
  String? _url;
  String? _error;
  int _generation = 0;
  bool _closed = false;

  JptAudioPhase get phase => _phase;
  String? get error => _error;
  String? get currentUrl => _url;

  void _update(JptAudioPhase phase, {String? error}) {
    if (_closed) return;
    _phase = phase;
    _error = error;
    notifyListeners();
  }

  void _handleEvent(JptAudioEvent event) {
    if (_closed || _url == null || _phase == JptAudioPhase.idle) return;
    if (event.error != null) {
      _update(JptAudioPhase.error, error: event.error);
    } else if (event.completed) {
      _update(JptAudioPhase.completed);
    } else if (event.loading) {
      _update(JptAudioPhase.loading);
    } else if (event.playing) {
      _update(JptAudioPhase.playing);
    } else if (_phase == JptAudioPhase.playing) {
      _update(JptAudioPhase.paused);
    }
  }

  Future<void> toggle(String? url) async {
    if (_closed) return;
    if (url == null || url.trim().isEmpty) {
      await stop();
      return;
    }
    if (_phase == JptAudioPhase.loading) return;
    final generation = ++_generation;
    try {
      if (_url == url && _phase == JptAudioPhase.playing) {
        await _backend.pause();
        if (!_closed && generation == _generation) {
          _update(JptAudioPhase.paused);
        }
        return;
      }
      if (_url == url && _phase == JptAudioPhase.paused) {
        _beginPlay(generation);
        return;
      }
      final replay = _url == url && _phase == JptAudioPhase.completed;
      _url = url;
      _update(JptAudioPhase.loading);
      if (replay) {
        await _backend.rewind();
      } else {
        await _backend.stop();
        if (_closed || generation != _generation) return;
        await _backend.load(url);
      }
      if (_closed || generation != _generation) return;
      _beginPlay(generation);
    } catch (_) {
      if (!_closed && generation == _generation) {
        _update(JptAudioPhase.error, error: 'Audio could not be played.');
      }
    }
  }

  void _beginPlay(int generation) {
    _update(JptAudioPhase.playing);
    // just_audio's play future completes at the end of playback, not at start.
    unawaited(
      _backend.play().catchError((Object error, StackTrace stack) {
        if (!_closed && generation == _generation) {
          _update(JptAudioPhase.error, error: 'Audio could not be played.');
        }
      }),
    );
  }

  Future<void> stop() async {
    if (_closed) return;
    ++_generation;
    _url = null;
    _update(JptAudioPhase.idle);
    try {
      await _backend.stop();
    } catch (_) {
      /* Leaving must stay safe. */
    }
  }

  @override
  void dispose() {
    if (_closed) return;
    _closed = true;
    ++_generation;
    _url = null;
    unawaited(_close());
    super.dispose();
  }

  Future<void> _close() async {
    // Begin stop and disposal immediately. Stream cancellation must not delay
    // either operation, including when the widget route is removed outright.
    await Future.wait<void>([
      Future<void>.sync(_backend.stop).catchError((Object _) {}),
      Future<void>.sync(_backend.dispose).catchError((Object _) {}),
      _subscription.cancel().catchError((Object _) {}),
    ]);
  }
}
