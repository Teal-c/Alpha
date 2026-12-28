import 'dart:typed_data';

/// One packet of an MPEG transport stream, read and changed in place.
extension type const TsPacket._(({Uint8List data, int at}) _place) {
  TsPacket(Uint8List data, int at) : this._((data: data, at: at));

  static const size = 188;
  static const sync = 0x47;

  /// Packets that only fill the line.
  static const nothing = 0x1fff;

  /// Clocks count 90000 times a second, and turn around after 26 hours.
  static const turn = 1 << 33;

  /// What is compared of a frame. Two of them seldom begin alike this long.
  static const _compared = 100;

  int _byte(int index) => _place.data[_place.at + index];

  int get pid => (_byte(1) & 0x1f) << 8 | _byte(2);
  bool get _begins => _byte(1) & 0x40 != 0;
  bool get _hasField => _byte(3) & 0x20 != 0;
  bool get hasPayload => _byte(3) & 0x10 != 0;

  int get counter => _byte(3) & 0x0f;
  set counter(int value) => _place.data[_place.at + 3] =
      _byte(3) & 0xf0 | value & 0x0f;

  int get _payload => 4 + (_hasField ? 1 + _byte(4) : 0);

  bool get _hasClock => _hasField && _byte(4) >= 7 && _byte(5) & 0x10 != 0;

  /// The clock of the stream, or null.
  int? get clock => _hasClock
      ? _byte(6) * (1 << 25) +
          (_byte(7) << 17) +
          (_byte(8) << 9) +
          (_byte(9) << 1) +
          (_byte(10) >> 7)
      : null;

  /// Where the header of a picture or a sound begins, or null.
  int? get _header {
    final at = _payload;
    if (!_begins || !hasPayload || at + 14 > size) return null;
    final isStart = _byte(at) == 0 && _byte(at + 1) == 0 && _byte(at + 2) == 1;
    // Sounds 0xc0 to 0xdf, pictures 0xe0 to 0xef, 0xbd and 0xfd for the rest.
    final kind = _byte(at + 3);
    final isKnown = kind >= 0xc0 && kind <= 0xef || kind == 0xbd || kind == 0xfd;
    return isStart && isKnown && _byte(at + 7) & 0x80 != 0 ? at : null;
  }

  /// When the picture that begins here is decoded, or null when none does.
  int? get pictureTime => switch (_header) {
        final at? when _byte(at + 3) & 0xf0 == 0xe0 => _decoded(at),
        _ => null,
      };

  /// The same for a sound.
  int? get soundTime => switch (_header) {
        final at? when _byte(at + 3) & 0xf0 != 0xe0 => _decoded(at),
        _ => null,
      };

  /// Unlike the time to show it, it always grows.
  int _decoded(int header) {
    final hasBoth = _byte(header + 7) & 0x40 != 0 && header + 19 <= size;
    return _time(header + (hasBoth ? 14 : 9));
  }

  /// A number made of the first bytes of the picture or sound that begins here.
  int get mark {
    final at = _header!;
    final from = at + 9 + _byte(at + 8);
    var mark = 0x811c9dc5;
    for (var i = from; i < size && i < from + _compared; i++) {
      mark = (mark ^ _byte(i)) * 0x01000193 & 0xffffffff;
    }
    return mark;
  }

  /// Moves every clock of the packet.
  void shift(int by) {
    final now = clock;
    if (now != null) {
      final moved = (now + by) % turn;
      final (data, at) = (_place.data, _place.at);
      data[at + 6] = moved >> 25;
      data[at + 7] = moved >> 17;
      data[at + 8] = moved >> 9;
      data[at + 9] = moved >> 1;
      data[at + 10] = _byte(10) & 0x7f | (moved & 1) << 7;
    }
    final header = _header;
    if (header == null) return;
    _shiftTime(header + 9, by);
    if (_byte(header + 7) & 0x40 != 0 && header + 19 <= size) {
      _shiftTime(header + 14, by);
    }
  }

  int _time(int i) =>
      (_byte(i) >> 1 & 7) * (1 << 30) +
      (_byte(i + 1) << 22) +
      (_byte(i + 2) >> 1 << 15) +
      (_byte(i + 3) << 7) +
      (_byte(i + 4) >> 1);

  void _shiftTime(int i, int by) {
    final moved = (_time(i) + by) % turn;
    final (data, at) = (_place.data, _place.at + i);
    data[at] = data[at] & 0xf1 | (moved >> 30 & 7) << 1;
    data[at + 1] = moved >> 22;
    data[at + 2] = (moved >> 15 & 0x7f) << 1 | 1;
    data[at + 3] = moved >> 7;
    data[at + 4] = (moved & 0x7f) << 1 | 1;
  }
}
