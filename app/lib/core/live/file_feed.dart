import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// A film from a server that hangs up now and then: called again from the very
/// byte where it stopped.
class FileFeed {
  FileFeed(this._url, this._headers);

  /// Nothing for this long: the connection is dead.
  static const _silence = Duration(seconds: 15);

  /// Without anything new for this long, the player is told.
  static const _patience = Duration(seconds: 90);
  static const _pauses = [0, 1, 2, 3];
  static final _place = RegExp(r'bytes (\d+)-(\d+)/');

  final Uri _url;
  final Map<String, String> _headers;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  final _lost = Stopwatch();
  bool _closed = false;

  void close() {
    _closed = true;
    _client.close(force: true);
  }

  /// [range] is what the player asks for, null for the whole file.
  Future<HttpClientResponse> call(String? range) async {
    final request = await _client.getUrl(_url);
    // The bytes are counted: they must come as they are.
    request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    _headers.forEach(request.headers.set);
    if (range != null) request.headers.set(HttpHeaders.rangeHeader, range);
    final answer = request.close();
    if (!_lost.isRunning) return answer;
    return answer.timeout(_patience, onTimeout: () {
      request.abort();
      throw TimeoutException(null);
    });
  }

  /// The body of [first], whole even when the server cuts it.
  Stream<List<int>> bytes(HttpClientResponse first) async* {
    final (start, end) = placeOf(first) ?? (0, first.contentLength - 1);
    var at = start;
    var tries = 0;
    HttpClientResponse? answer = first;
    while (answer != null && !_closed) {
      try {
        await for (final chunk in answer.timeout(_silence)) {
          if (_lost.isRunning) _found();
          tries = 0;
          at += chunk.length;
          yield chunk;
        }
      } on Exception {
        // Cut in the middle.
      }
      // Without a length, an end is an end.
      if (_closed || end < start || at > end) return;
      _lost.start();
      answer = null;
      while (answer == null && !_closed && _lost.elapsed < _patience) {
        await Future<void>.delayed(
          Duration(seconds: _pauses[min(tries++, _pauses.length - 1)]),
        );
        answer = await _again(at, end);
      }
    }
  }

  /// The first and the last byte of a part of the file.
  static (int, int)? placeOf(HttpClientResponse answer) {
    final said = answer.headers.value(HttpHeaders.contentRangeHeader);
    final match = said == null ? null : _place.firstMatch(said);
    return match == null
        ? null
        : (int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  void _found() {
    debugPrint('Film : repris après ${_lost.elapsedMilliseconds} ms');
    _lost
      ..stop()
      ..reset();
  }

  Future<HttpClientResponse?> _again(int from, int end) async {
    // Left during the pause.
    if (_closed) return null;
    try {
      final answer = await call('bytes=$from-$end');
      if (answer.statusCode == HttpStatus.partialContent &&
          placeOf(answer)?.$1 == from) {
        return answer;
      }
      debugPrint('Film : refus ${answer.statusCode}');
      // Maybe the whole file: not to be read.
      await answer.listen((_) {}).cancel();
    } on Exception {
      // Tried again until the patience ends.
    }
    return null;
  }
}
