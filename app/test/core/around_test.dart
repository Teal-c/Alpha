import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/around.dart';

void main() {
  test('the ends of a list meet', () {
    expect(around(1, 1, 5), 2);
    expect(around(4, 1, 5), 0);
    expect(around(0, -1, 5), 4);
    expect(around(0, 1, 1), 0);
    expect(around(0, 1, 0), 0);
  });

  test('a page stops at the end, then goes around', () {
    expect(around(1, 8, 5), 4);
    expect(around(4, 8, 5), 0);
    expect(around(3, -8, 5), 0);
    expect(around(0, -8, 5), 4);
  });

  test('an arrow kept down stops at the end', () {
    expect(around(3, 1, 5, held: true), 4);
    expect(around(4, 1, 5, held: true), 4);
    expect(around(0, -1, 5, held: true), 0);
  });

  test('a list that became shorter goes on from its end', () {
    expect(around(9, -1, 5), 3);
    expect(around(9, 1, 5), 0);
  });
}
