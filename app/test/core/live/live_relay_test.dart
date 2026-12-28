import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/live/live_relay.dart';

import 'packets.dart';

void main() {
  late HttpServer server;
  late LiveRelay relay;
  late Uri channel;
  late List<HttpRequest> asked;
  late Future<void> Function(int call, HttpResponse answer) give;
  var open = 0;
  var most = 0;

  setUp(() async {
    relay = LiveRelay();
    asked = [];
    open = most = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    channel = Uri.parse('http://127.0.0.1:${server.port}/live/a/b/1.ts');
    server.listen((request) async {
      asked.add(request);
      most = most > ++open ? most : open;
      try {
        await give(asked.length, request.response);
        await request.response.close();
      } on Object {
        // The relay hung up.
      }
      open--;
    });
  });
  tearDown(() async {
    await relay.dispose();
    await server.close(force: true);
  });

  Future<HttpClientResponse> play(Uri url) async {
    final request = await HttpClient().getUrl(url);
    request.headers.set('User-Agent', 'Player');
    return request.close();
  }

  Future<List<int>> read(Uri url, int count) async {
    final bytes = <int>[];
    await for (final chunk in await play(url)) {
      bytes.addAll(chunk);
      if (bytes.length >= count * 188) break;
    }
    return bytes;
  }

  test('a server that hangs up and repeats itself gives a single stream',
      () async {
    give = (call, answer) async =>
        answer.add(packets((call - 1) * 60, (call - 1) * 60 + 100));
    final bytes = await read(await relay.open(channel, {'X-Key': 'k'}), 220);
    expect(numbers(bytes), range(0, 220));
    expect(asked, hasLength(3));
    expect(most, 1, reason: 'one connection at a time');
    expect(asked.last.headers.value('User-Agent'), 'Player');
    expect(asked.last.headers.value('X-Key'), 'k');
  });

  test('a refusal between two pieces is tried again', () async {
    give = (call, answer) async {
      if (call == 2) {
        answer.statusCode = 403;
      } else {
        answer.add(packets(call == 1 ? 0 : 50, call == 1 ? 100 : 160));
      }
    };
    expect(
      numbers(await read(await relay.open(channel, {}), 160)),
      range(0, 160),
    );
  });

  test('a refusal at first is told to the player', () async {
    give = (_, answer) async => answer.statusCode = 403;
    expect((await play(await relay.open(channel, {}))).statusCode, 403);
    expect(asked, hasLength(1));
  });

  test('leaving hangs up at once, and the address is worth nothing after',
      () async {
    // A plain socket: it sees the end of the connection.
    final plain = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(plain.close);
    final gone = Completer<void>();
    var calls = 0;
    plain.listen((socket) {
      calls++;
      socket
        ..write('HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n')
        ..add(packets(0, 100));
      void end([Object? _]) {
        if (!gone.isCompleted) gone.complete();
        socket.destroy();
      }

      socket.listen((_) {}, onDone: end, onError: end);
    });
    final url = await relay.open(
      Uri.parse('http://127.0.0.1:${plain.port}/live/a/b/1.ts'),
      {},
    );
    final seen = Completer<void>();
    final listening = (await play(url)).listen((_) {
      if (!seen.isCompleted) seen.complete();
    }, onError: (_) {});
    await seen.future;
    relay.close();
    await gone.future.timeout(const Duration(seconds: 1));
    await listening.cancel();
    expect((await play(url)).statusCode, 404);
    expect(calls, 1);
  });
}
