import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum InternetStatus { checking, online, offline }

/// A network interface alone is insufficient (for example, captive Wi-Fi).
/// Verify a fresh HTTPS response from this app's own Firebase Hosting endpoint.
class InternetAccess extends ChangeNotifier {
  InternetAccess({
    Future<bool> Function()? probe,
    Future<bool> Function()? hasInterface,
    Stream<bool>? interfaceChanges,
    this.interval = const Duration(seconds: 15),
  }) : _probe = probe ?? probeFirebaseHosting,
       _hasInterface = hasInterface ?? _nativeHasInterface,
       _changes =
           interfaceChanges ??
           Connectivity().onConnectivityChanged.map(
             (results) => results.any((r) => r != ConnectivityResult.none),
           );

  static const projectId = 'michi-japan-prep-20261013';
  final Future<bool> Function() _probe, _hasInterface;
  final Stream<bool> _changes;
  final Duration interval;
  InternetStatus _status = InternetStatus.checking;
  InternetStatus get status => _status;
  bool get online => _status == InternetStatus.online;
  Timer? _timer;
  StreamSubscription<bool>? _subscription;
  Future<bool>? _checkInFlight;
  int _generation = 0;
  bool _paused = true, _disposed = false, _periodicCheck = false;

  static Future<bool> _nativeHasInterface() async =>
      (await Connectivity().checkConnectivity()).any(
        (r) => r != ConnectivityResult.none,
      );

  static bool validHealthResponse(int code, String body) {
    if (code != 200 || body.length > 1024) return false;
    try {
      final data = jsonDecode(body);
      return data is Map &&
          data['projectId'] == projectId &&
          data['service'] == 'michi-connectivity' &&
          data['available'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> probeFirebaseHosting() async {
    final client = http.Client();
    try {
      final request = http.Request(
        'GET',
        Uri.https('$projectId.web.app', '/connectivity.json', {
          'check': DateTime.now().microsecondsSinceEpoch.toString(),
        }),
      )..followRedirects = false;
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 5));
      if (response.contentLength != null && response.contentLength! > 1024) {
        return false;
      }
      final content = await http.Response.fromStream(response)
          .timeout(const Duration(seconds: 5));
      return validHealthResponse(content.statusCode, content.body);
    } catch (_) {
      return false;
    } finally {
      client.close();
    }
  }

  void _set(InternetStatus value) {
    if (_disposed || _status == value) return;
    _status = value;
    notifyListeners();
  }

  void _invalidateProbe() {
    _generation++;
    _checkInFlight = null;
  }

  Future<void> start() async {
    if (_disposed) return;
    _paused = false;
    _subscription ??= _changes.listen(
      (available) {
        if (_paused || _disposed) return;
        // Invalidate an in-flight successful probe immediately on disconnect.
        if (!available) {
          _invalidateProbe();
          _set(InternetStatus.offline);
        } else {
          // An interface-change event needs a fresh proof even if both the
          // previous and new networks expose an interface (Wi-Fi to mobile).
          _invalidateProbe();
          unawaited(check(blockUntilVerified: true));
        }
      },
      onError: (_) {
        if (_paused || _disposed) return;
        _invalidateProbe();
        _set(InternetStatus.offline);
      },
    );
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) async {
      if (_paused || _periodicCheck) return;
      _periodicCheck = true;
      try {
        await check();
      } finally {
        _periodicCheck = false;
      }
    });
    await check(blockUntilVerified: true);
  }

  Future<bool> check({bool blockUntilVerified = false}) {
    if (_disposed || _paused) return Future<bool>.value(false);
    if (blockUntilVerified) _set(InternetStatus.checking);
    final active = _checkInFlight;
    if (active != null) return active;
    late final Future<bool> request;
    request = _check().whenComplete(() {
      if (identical(_checkInFlight, request)) _checkInFlight = null;
    });
    _checkInFlight = request;
    return request;
  }

  Future<bool> _check() async {
    final generation = ++_generation;
    var reachable = false;
    try {
      reachable =
          await _hasInterface().timeout(const Duration(seconds: 3)) &&
          await _probe().timeout(const Duration(seconds: 6));
    } catch (_) {
      /* An unavailable probe closes access. */
    }
    if (_disposed || _paused || generation != _generation) return false;
    _set(reachable ? InternetStatus.online : InternetStatus.offline);
    return reachable;
  }

  void pause() {
    _paused = true;
    _invalidateProbe();
    _timer?.cancel();
    _set(InternetStatus.checking);
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidateProbe();
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
