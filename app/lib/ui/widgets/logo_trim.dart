import 'dart:typed_data';

/// The part of a picture that is worth showing.
typedef Trim = ({int left, int top, int width, int height});

const _faint = 24;
const _near = 14;
const _different = 30;

/// Where the drawing is in the [rgba] pixels of a logo: many sources put a
/// small one in the middle of a large empty square. The ground is what the
/// four corners have in common; without that, the whole picture is kept.
Trim trimOf(Uint8List rgba, int width, int height) {
  final whole = (left: 0, top: 0, width: width, height: height);
  if (width < 3 || height < 3) return whole;
  final corners = [
    0,
    (width - 1) * 4,
    (height - 1) * width * 4,
    (height * width - 1) * 4,
  ];
  final clear = corners.every((at) => rgba[at + 3] < _faint);
  final plain = !clear &&
      corners.every((at) =>
          rgba[at + 3] > 255 - _faint && _apart(rgba, at, 0) <= _near);
  if (!clear && !plain) return whole;

  var (left, top, right, bottom) = (width, height, -1, -1);
  for (var y = 0, at = 0; y < height; y++) {
    for (var x = 0; x < width; x++, at += 4) {
      if (clear ? rgba[at + 3] < _faint : _apart(rgba, at, 0) < _different) {
        continue;
      }
      if (x < left) left = x;
      if (x > right) right = x;
      if (y < top) top = y;
      bottom = y;
    }
  }
  if (right < 0) return whole;
  // A coloured ground stays a little around the drawing, as a plate.
  final edge = clear ? 0 : ((right - left + bottom - top) * 0.05).ceil() + 1;
  left = (left - edge).clamp(0, width);
  top = (top - edge).clamp(0, height);
  return (
    left: left,
    top: top,
    width: (right + edge + 1).clamp(0, width) - left,
    height: (bottom + edge + 1).clamp(0, height) - top,
  );
}

int _apart(Uint8List rgba, int a, int b) {
  var most = 0;
  for (var i = 0; i < 4; i++) {
    final gap = (rgba[a + i] - rgba[b + i]).abs();
    if (gap > most) most = gap;
  }
  return most;
}

/// The pixels of [part] alone.
Uint8List cut(Uint8List rgba, int width, Trim part) {
  final out = Uint8List(part.width * part.height * 4);
  for (var y = 0; y < part.height; y++) {
    final from = ((part.top + y) * width + part.left) * 4;
    out.setRange(
      y * part.width * 4,
      (y + 1) * part.width * 4,
      rgba,
      from,
    );
  }
  return out;
}
