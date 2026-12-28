import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/live/splice.dart';

import 'packets.dart';

void main() {
  /// Sends [pieces] with a cut between them, by [step] bytes.
  List<int> join(List<List<int>> pieces, {int step = 1000}) {
    final splice = Splice();
    final out = <int>[];
    for (final piece in pieces) {
      for (var at = 0; at < piece.length; at += step) {
        out.addAll(splice.add(
          piece.sublist(at, (at + step).clamp(0, piece.length)),
        ));
      }
      splice.cut();
    }
    return out;
  }

  test('what a server sends again is dropped, to the packet', () {
    for (final step in [100, 188, 1000, 100000]) {
      for (final end in [100, 101, 102, 103]) {
        final out = join([packets(0, end), packets(41, 200)], step: step);
        expect(out, packets(0, 200), reason: '$step, $end');
      }
    }
  });

  test('another server, with another clock, gives the very same stream', () {
    // Twenty seconds ahead, then behind, and packets numbered otherwise.
    for (final clock in [1800000, -1800000]) {
      const first = 3000000;
      final out = join([
        packets(0, 101, clock: first),
        packets(40, 200, clock: first + clock, counters: 5),
        packets(150, 300, clock: first, counters: 9),
      ]);
      expect(out, packets(0, 300, clock: first), reason: '$clock');
    }
  });

  test('a packet cut in two is asked again', () {
    final out = join([packets(0, 100).sublist(0, 99 * 188 + 50), packets(60, 150)]);
    expect(out, packets(0, 150));
  });

  test('after a hole, nothing more is lost', () {
    expect(
      numbers(join([packets(0, 50), packets(80, 180)])),
      [...range(0, 50), ...range(80, 180)],
    );
  });

  test('the clock may turn around in the repeated part', () {
    const clock = (1 << 33) - 50 * 900;
    final out = join([
      packets(0, 100, clock: clock),
      packets(20, 160, clock: clock),
    ]);
    expect(out, packets(0, 160, clock: clock));
  });

  test('a second cut inside the repeated part keeps the place', () {
    final out = join([packets(0, 100), packets(28, 60), packets(40, 140)]);
    expect(out, packets(0, 140));
  });

  test('a still image is not taken for the end of what was received', () {
    bool still(int number) => number >= 40 && number < 140;
    for (final clock in [0, 1800000]) {
      final out = join([
        packets(0, 120, still: still),
        packets(20, 200, clock: clock, still: still),
      ]);
      expect(out, packets(0, 200, still: still), reason: '$clock');
    }
  });

  test('in a still image, the sound tells the place', () {
    bool still(int number) => number >= 40 && number < 140;
    for (final clock in [0, 1800000, -1800000]) {
      final out = join([
        packets(0, 121, clock: 3000000, still: still),
        packets(60, 200, clock: 3000000 + clock, still: still),
      ]);
      expect(out, packets(0, 200, clock: 3000000, still: still));
    }
  });

  test('a still and silent image never waits for ever', () async {
    final splice = Splice();
    List<int> piece(int from, int to, int clock) =>
        packets(from, to, clock: clock, still: (_) => true, silent: true);
    splice
      ..add(piece(0, 400, 3000000))
      ..cut();
    final fresh = <int>[...splice.add(piece(200, 440, 4800000))];
    await Future<void>.delayed(const Duration(seconds: 3));
    fresh.addAll(splice.add(piece(440, 480, 4800000)));
    expect(fresh, isNotEmpty);
    splice.cut();
    expect(splice.add(piece(480, 1000, 3000000)), isNotEmpty);
  });

  test('without pictures, the clock decides', () {
    final out = join([
      packets(0, 100, pictures: false),
      packets(40, 160, pictures: false),
    ]);
    expect(numbers(out), range(0, 160));
  });

  test('other formats go through as they are', () {
    final other = List.generate(9000, (i) => i % 251);
    expect(join([other]), other);
  });
}
