import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/live/live_relay.dart';
import 'package:alpha/core/live/splice.dart';

import 'packets.dart';

/// A packet lasts ten milliseconds, and a picture begins every fourth one.
Duration _time(int packets) => Duration(milliseconds: packets * 10);

void main() {
  test('the time received is counted across a cut', () {
    final splice = Splice()..add(packets(0, 1001));
    expect(splice.received, _time(1000));
    splice
      ..cut(overlap: _time(500))
      // The clock of this server starts again at each request.
      ..add(packets(500, 2001, clock: -500 * 900));
    expect(splice.received, _time(2000));
    // From the first picture recognized for sure.
    expect(splice.repeated.inMilliseconds, inInclusiveRange(4500, 5000));
  });

  test('a clock set again at each request gives the very same stream', () {
    final splice = Splice();
    final out = [...splice.add(packets(0, 9001))];
    splice.cut(overlap: _time(3000));
    out.addAll(splice.add(packets(6000, 12000, clock: -6000 * 900)));
    expect(out, packets(0, 12000));
  });

  test('when nothing can be recognized, what was asked tells the place',
      () async {
    // A still image without a sound: any place looks like another.
    List<int> still(int from, int to, {int clock = 0}) =>
        packets(from, to, clock: clock, still: (_) => true, silent: true);
    final splice = Splice();
    final out = [...splice.add(still(0, 9001))];
    splice.cut(overlap: _time(3000));
    for (var at = 6000; at < 12000; at += 1000) {
      out.addAll(splice.add(still(at, at + 1000, clock: -6000 * 900)));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    expect(numbers(out), range(0, 12000));
  });

  group('from a server', () {
    late HttpServer server;
    late LiveRelay relay;
    late List<int> asked;

    /// Refuses the calls of these numbers.
    late Set<int> refused;

    /// Each answer gives 3000 packets from the one in the address.
    setUp(() async {
      relay = LiveRelay();
      asked = [];
      refused = {};
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final from = int.parse(request.uri.pathSegments.last.split('.').first);
        asked.add(from);
        final answer = request.response;
        refused.contains(asked.length)
            ? answer.statusCode = 503
            : answer.add(packets(from, from + 3000, clock: -from * 900));
        await answer.close();
      });
    });
    tearDown(() async {
      await relay.dispose();
      await server.close(force: true);
    });

    Uri from(int packet) =>
        Uri.parse('http://127.0.0.1:${server.port}/past/$packet.ts');

    /// Until the player has nothing more to read.
    Future<List<int>> watch({required int end}) async {
      final url = await relay.open(from(0), const {}, following: (received, {required stuck}) {
        final at = received.inMilliseconds ~/ 10;
        if (at > end) return null;
        final start = (at - 500) ~/ 1000 * 1000;
        return (url: from(start), overlap: _time(at - start));
      });
      final answer = await (await HttpClient().getUrl(url)).close();
      return [await for (final chunk in answer) ...chunk];
    }

    test('a programme cut again and again is a single one, then ends',
        () async {
      expect(numbers(await watch(end: 8500)), range(0, 9000));
      expect(asked, [0, 2000, 4000, 6000]);
    });

    test('a busy server is called again for the same part', () async {
      refused = {2, 3};
      expect(numbers(await watch(end: 4500)), range(0, 5000));
      expect(asked, [0, 2000, 2000, 2000]);
    });
  });
}
