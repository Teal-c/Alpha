/// Packets of a transport stream. Every fourth one begins a picture and holds
/// the clock; the others are the rest of the picture, or a sound. The last two
/// bytes say the number of the packet. A [packet] of a still image looks like
/// the others.
const _every = 4;
const _step = 900;
const _turn = 1 << 33;

/// [counters] moves the numbering of the packets, as another server does.
List<int> packet(
  int number, {
  int clock = 0,
  int counters = 0,
  bool pictures = true,
  bool still = false,
  bool silent = false,
}) {
  final begins = number % _every == 0;
  final isSound = number % _every == 3;
  final now = (clock + number * _step) % _turn;
  final before = isSound
      ? number ~/ _every
      : number - (number + 1) ~/ _every;
  final head = [
    0x47,
    (begins || isSound) && pictures ? 0x41 : 0x01,
    isSound ? 1 : 0,
    (begins ? 0x30 : 0x10) | (before + counters) & 0x0f,
    if (begins) ...[
      7, 0x10,
      now >> 25 & 0xff, now >> 17 & 0xff, now >> 9 & 0xff, now >> 1 & 0xff,
      (now & 1) << 7 | 0x7e, 0,
    ],
    if ((begins || isSound) && pictures) ...[
      0, 0, 1, isSound ? 0xc0 : 0xe0, 0, 0, 0x80, 0x80, 5,
      0x21 | (now >> 30 & 7) << 1, now >> 22 & 0xff,
      (now >> 15 & 0x7f) << 1 | 1, now >> 7 & 0xff, (now & 0x7f) << 1 | 1,
    ],
    if (still && (silent || !isSound)) ...[0, 0] else ...[number >> 8, number & 0xff],
  ];
  return [
    ...head,
    ...List.filled(186 - head.length, 0),
    number >> 8, number & 0xff,
  ];
}

List<int> packets(
  int from,
  int to, {
  int clock = 0,
  int counters = 0,
  bool pictures = true,
  bool Function(int number)? still,
  bool silent = false,
}) =>
    [
      for (var i = from; i < to; i++)
        ...packet(
          i,
          clock: clock,
          counters: counters,
          pictures: pictures,
          still: still?.call(i) ?? false,
          silent: silent,
        ),
    ];

/// The numbers of the packets in [bytes], which must be whole.
List<int> numbers(List<int> bytes) {
  if (bytes.length % 188 != 0) throw StateError('A packet was cut');
  return [
    for (var end = 188; end <= bytes.length; end += 188)
      bytes[end - 2] << 8 | bytes[end - 1],
  ];
}

List<int> range(int from, int to) => [for (var i = from; i < to; i++) i];
