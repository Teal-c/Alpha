import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/ui/widgets/logo_trim.dart';

Uint8List _draw(
  int width,
  int height,
  List<int> ground, [
  (int, int, int, int)? box,
]) {
  final out = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final inside = box != null &&
          x >= box.$1 &&
          y >= box.$2 &&
          x < box.$1 + box.$3 &&
          y < box.$2 + box.$4;
      out.setAll((y * width + x) * 4, inside ? [200, 0, 0, 255] : ground);
    }
  }
  return out;
}

void main() {
  const clear = [0, 0, 0, 0];
  const white = [255, 255, 255, 255];

  test('the empty space around a logo goes', () {
    final logo = _draw(50, 50, clear, (20, 22, 10, 6));
    final part = trimOf(logo, 50, 50);
    expect(part, (left: 20, top: 22, width: 10, height: 6));
    final pixels = cut(logo, 50, part);
    expect(pixels, hasLength(10 * 6 * 4));
    expect(pixels.sublist(0, 4), [200, 0, 0, 255]);
    expect(pixels.sublist(pixels.length - 4), [200, 0, 0, 255]);
  });

  test('a coloured ground stays a little around', () {
    final part = trimOf(_draw(60, 60, white, (20, 25, 20, 10)), 60, 60);
    expect(part.left, inInclusiveRange(16, 19));
    expect(part.width, inInclusiveRange(22, 28));
    expect(part.top, lessThan(25));
  });

  test('a logo that fills its picture, or an empty one, is kept whole', () {
    const whole = (left: 0, top: 0, width: 30, height: 20);
    expect(trimOf(_draw(30, 20, clear), 30, 20), whole);
    expect(trimOf(_draw(30, 20, white), 30, 20), whole);
    expect(trimOf(_draw(30, 20, clear, (0, 0, 30, 20)), 30, 20), whole);
    // Corners that have nothing in common: a picture, not a ground.
    expect(trimOf(_draw(30, 20, white, (0, 0, 15, 20)), 30, 20), whole);
  });
}
