import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/live/live_relay.dart';

void main() {
  final film = [for (var i = 0; i < 100000; i++) i * 7 % 251];
  late HttpServer server;
  late LiveRelay relay;
  late List<String?> asked;
  late Set<int> refused;
  late bool knowsRanges;

  /// Gives 30000 bytes, then hangs up in the middle.
  Future<void> give(HttpRequest request) async {
    final range = request.headers.value('range');
    asked.add(range);
    final answer = request.response;
    if (refused.contains(asked.length)) {
      answer.statusCode = 503;
      return answer.close();
    }
    final parts = knowsRanges
        ? RegExp(r'bytes=(\d+)-(\d*)').firstMatch(range ?? '')
        : null;
    final from = int.parse(parts?.group(1) ?? '0');
    final to = int.tryParse(parts?.group(2) ?? '') ?? film.length - 1;
    if (parts != null) {
      answer
        ..statusCode = 206
        ..headers.set('content-range', 'bytes $from-$to/${film.length}');
    }
    answer.headers.contentType = ContentType('video', 'mp4');
    answer.contentLength = to + 1 - from;
    final part = film.sublist(from, to + 1);
    if (part.length <= 30000) {
      answer.add(part);
      return answer.close();
    }
    answer.add(part.sublist(0, 30000));
    try {
      // Less than what was said: the socket is destroyed.
      await answer.close();
    } on HttpException {
      // As wanted.
    }
  }

  setUp(() async {
    relay = LiveRelay();
    asked = [];
    refused = {};
    knowsRanges = true;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen(give);
  });
  tearDown(() async {
    await relay.dispose();
    await server.close(force: true);
  });

  Future<HttpClientResponse> play({String? range}) async {
    final url = await relay.open(
      Uri.parse('http://127.0.0.1:${server.port}/movie/a/b/1.mp4'),
      const {},
      isFile: true,
    );
    expect(url.path, endsWith('.mp4'));
    final request = await HttpClient().getUrl(url);
    if (range != null) request.headers.set('Range', range);
    return request.close();
  }

  Future<List<int>> read(HttpClientResponse answer) async =>
      [await for (final chunk in answer) ...chunk];

  test('a film cut again and again comes whole', () async {
    final answer = await play();
    expect(answer.contentLength, film.length);
    expect(answer.headers.contentType?.mimeType, 'video/mp4');
    expect(await read(answer), film);
    expect(asked, [
      null,
      for (final from in [30000, 60000, 90000]) 'bytes=$from-99999',
    ]);
  });

  test('from the middle, with refusals after a cut', () async {
    refused = {2, 3};
    final answer = await play(range: 'bytes=50000-');
    expect(answer.statusCode, 206);
    expect(answer.headers.value('content-range'), 'bytes 50000-99999/100000');
    expect(await read(answer), film.sublist(50000));
  });

  test('the address of before is told from the one that plays', () async {
    final url = Uri.parse('http://127.0.0.1:${server.port}/movie/a/b/1.mp4');
    final before = await relay.open(url, const {}, isFile: true);
    expect(relay.isLeftBehind('Failed to open $before.'), isFalse);
    final now = await relay.open(url, const {}, isFile: true);
    expect(relay.isLeftBehind('Failed to open $before.'), isTrue);
    expect(relay.isLeftBehind('Failed to open $now.'), isFalse);
    // Not one of the relay.
    expect(relay.isLeftBehind('Failed to open $url.'), isFalse);
  });

  test('a refusal at first is told to the player', () async {
    refused = {1};
    expect((await play()).statusCode, 503);
    expect(asked, hasLength(1));
  });

  test('a server without parts never gives the start again', () async {
    knowsRanges = false;
    final answer = await play();
    final bytes = <int>[];
    final done = answer.listen(bytes.addAll).asFuture<void>().then((_) {},
        onError: (_) {});
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(bytes, film.sublist(0, 30000));
    relay.close();
    await done;
  });
}
