import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'splice.dart';

/// Where to ask for what follows a cut, and how much of it was already
/// received.
typedef Rest = ({Uri url, Duration overlap});

/// Gives the address of what comes after the time received since the start, or
/// null when nothing does. With [stuck], the last answer brought nothing new.
typedef Following = Rest? Function(Duration received, {required bool stuck});

/// How long to wait for a server.
typedef _Pace = ({
  String name,

  /// For the first bytes.
  Duration start,

  /// Nothing for this long: the connection is dead.
  Duration silence,

  /// Without anything new for this long, the player is told.
  Duration patience,
});

/// A stream called again each time the server hangs up: a channel at the same
/// address, a past programme from where it was cut.
class Feed {
  Feed(this._url, this._headers, [this._following])
      : _pace = _following == null ? _live : _past;

  static const _Pace _live = (
    name: 'Direct',
    start: Duration(seconds: 5),
    silence: Duration(seconds: 5),
    patience: Duration(seconds: 25),
  );

  /// The server looks for the file, for half a minute at times. The player waits
  /// a little longer than all this.
  static const _Pace _past = (
    name: 'Replay',
    start: Duration(seconds: 55),
    silence: Duration(seconds: 15),
    patience: Duration(seconds: 90),
  );

  /// A connection that held longer than this is called again at once.
  static const _shortest = Duration(seconds: 4);
  static const _pauses = [0, 1, 2, 3];

  final Uri _url;
  final Map<String, String> _headers;
  final Following? _following;
  final _Pace _pace;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  final _splice = Splice();
  final _lost = Stopwatch();
  bool _closed = false;

  void close() {
    _closed = true;
    _client.close(force: true);
  }

  Future<HttpClientResponse> call([Uri? url]) async {
    final request = await _client.getUrl(url ?? _url);
    request.headers.removeAll(HttpHeaders.acceptEncodingHeader);
    _headers.forEach(request.headers.set);
    final answer = request.close();
    if (!_lost.isRunning) return answer;
    return answer.timeout(_pace.patience, onTimeout: () {
      request.abort();
      throw TimeoutException(null);
    });
  }

  Stream<List<int>> bytes(HttpClientResponse first) async* {
    HttpClientResponse? answer = first;
    var tries = 0;
    var started = false;
    while (answer != null && !_closed) {
      final held = Stopwatch()..start();
      try {
        final limit = started ? _pace.silence : _pace.start;
        await for (final chunk in answer.timeout(limit)) {
          final fresh = _splice.add(chunk);
          if (fresh.isEmpty) continue;
          started = true;
          if (_lost.isRunning) _found();
          yield fresh;
        }
      } on Exception {
        // Cut in the middle: the same as an end.
      }
      if (_closed) return;
      final rest = _rest();
      if (rest == null) return;
      _splice.cut(overlap: _following == null ? null : rest.overlap);
      _lost.start();
      if (held.elapsed > _shortest) tries = 0;
      answer = null;
      while (answer == null && !_closed && _lost.elapsed < _pace.patience) {
        await Future<void>.delayed(
          Duration(seconds: _pauses[min(tries++, _pauses.length - 1)]),
        );
        answer = await _again(rest.url);
      }
    }
  }

  /// A channel has no end. Of a past programme without a picture, nobody knows
  /// how far it went.
  Rest? _rest() {
    final following = _following;
    if (following == null) return (url: _url, overlap: Duration.zero);
    final received = _splice.received;
    return received == Duration.zero
        ? null
        : following(received, stuck: _lost.isRunning);
  }

  void _found() {
    debugPrint('${_pace.name} : repris après ${_lost.elapsedMilliseconds} ms, '
        '${_splice.repeated.inMilliseconds} ms déjà reçues, '
        'horloge décalée de ${_splice.clockGap.inMilliseconds} ms');
    _lost
      ..stop()
      ..reset();
  }

  Future<HttpClientResponse?> _again(Uri url) async {
    // Left during the pause.
    if (_closed) return null;
    try {
      final answer = await call(url);
      if (answer.statusCode == HttpStatus.ok) return answer;
      debugPrint('${_pace.name} : refus ${answer.statusCode}');
      await answer.drain<void>();
    } on Exception {
      // Tried again until the patience ends.
    }
    return null;
  }
}
