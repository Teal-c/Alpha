import 'dart:typed_data';

import 'known_frames.dart';
import 'ts_packet.dart';

enum _Stage { flowing, searching, dropping, finishing, byClock }

/// Joins the pieces of an MPEG-TS stream that a server cuts now and then.
///
/// Many servers begin each answer with the last seconds already sent, and one
/// subscription may be served by several of them, with clocks that disagree. So
/// the pictures and the sounds themselves tell what was received; the clocks are
/// then moved to go on from there. Without any, the clock decides.
class Splice {
  static const _size = TsPacket.size;

  /// Further back than this, the clock was set again: nothing to compare.
  static const _furthest = 180 * 90000;

  /// Nothing known after this much: everything goes through.
  static const _mostHeld = 8 * 1024 * 1024;
  static const _longest = Duration(milliseconds: 2500);
  static const _mostUnknown = 10;

  /// Servers round the clock, by less than this.
  static const _same = 900;

  /// Pictures further apart than this: the clock was set again.
  static const _pictureGap = 10 * 90000;

  /// Past programmes are asked by whole minutes: a clock this close to what is
  /// expected goes on from the one before, another one was set again.
  static const _halfMinute = 30 * 90000;

  _Stage _stage = _Stage.flowing;
  Uint8List _rest = Uint8List(0);
  bool _aligned = false;

  /// Not a transport stream: left as it is.
  bool _foreign = false;

  final _pictures = KnownFrames();
  final _sounds = KnownFrames();
  int? _soundPid;
  final _held = BytesBuilder(copy: false);
  final _searching = Stopwatch();
  int _unknown = 0;
  int? _firstClock;

  /// The shift of the clocks when several places look alike.
  int? _guess;

  /// The last clock that went out, and the packets that carry it.
  int? _clock;
  int? _clockPid;

  /// Packets of each kind since the last picture began, itself included.
  Map<int, int> _since = {};
  Map<int, int> _left = {};

  /// What brings the clocks of this answer to those of the first one.
  int _shift = 0;
  final Map<int, int> _counters = {};
  final Map<int, int> _counterShifts = {};
  bool _joined = false;

  /// The packets kept in a row, not sent out yet: where, and how long.
  final _out = BytesBuilder(copy: false);
  int _run = 0;
  int _length = 0;

  /// What this answer should repeat, when it was asked from a given time.
  int? _overlap;
  int _span = 0;

  /// The time that went out, from the first picture to the last one.
  Duration get received => Duration(milliseconds: _span ~/ 90);

  /// How much the last answer repeated, zero when nothing.
  Duration repeated = Duration.zero;

  /// How far its clock was from the one before.
  Duration get clockGap => Duration(milliseconds: _shift ~/ 90);

  /// The stream was cut: the next bytes come from a new answer. It should begin
  /// with [overlap] already received, when that is known.
  void cut({Duration? overlap}) {
    _overlap = overlap == null ? null : overlap.inMilliseconds * 90;
    _rest = Uint8List(0);
    _held.clear();
    _aligned = false;
    repeated = Duration.zero;
    _shift = 0;
    _counterShifts.clear();
    _joined = true;
    _pictures.startSearch();
    _sounds.startSearch();
    _guess = null;
    _searching.reset();
    _unknown = 0;
    _firstClock = null;
    _stage = _clock == null && _pictures.isEmpty
        ? _Stage.flowing
        : _Stage.searching;
  }

  /// What is new in [bytes], maybe nothing.
  Uint8List add(List<int> bytes) {
    final data = _join(_rest, bytes);
    if (_foreign) return data;
    var at = 0;
    if (!_aligned) {
      final start = _findStart(data, 0);
      if (start == null) {
        final isShort = data.length < _size * 20;
        _rest = isShort ? data : Uint8List(0);
        _foreign = !isShort;
        return isShort ? Uint8List(0) : data;
      }
      _aligned = true;
      at = start;
    }
    if (_stage == _Stage.searching) _searching.start();
    while (at + _size <= data.length) {
      if (data[at] != TsPacket.sync) {
        _flush(data);
        at = _findStart(data, at) ?? data.length;
        continue;
      }
      _take(data, at);
      at += _size;
    }
    _flush(data);
    _rest = Uint8List.sublistView(data, at.clamp(0, data.length));
    return _out.takeBytes();
  }

  void _take(Uint8List data, int at) {
    final packet = TsPacket(data, at);
    switch (_stage) {
      case _Stage.flowing:
        _keep(data, at, packet);
      case _Stage.searching:
        _search(data, at, packet);
      case _Stage.dropping:
        _drop(data, at, packet);
      case _Stage.finishing:
        _finish(data, at, packet);
      case _Stage.byClock:
        final clock = packet.pid == _clockPid ? packet.clock : null;
        if (clock == null) return;
        final behind = _behind(clock);
        if (behind >= 0 && behind < _furthest) return;
        _stage = _Stage.flowing;
        _keep(data, at, packet);
    }
  }

  /// Up to the last picture received.
  void _drop(Uint8List data, int at, TsPacket packet) {
    final time = packet.pictureTime;
    if (time == null) return;
    final after = _signed(time + _shift - _pictures.lastTime);
    if (after < -_same) return;
    _stage = _Stage.finishing;
    _left = after > _same ? {} : {..._since};
    _finish(data, at, packet);
  }

  void _search(Uint8List data, int at, TsPacket packet) {
    _clockPid ??= packet.clock == null ? null : packet.pid;
    if (packet.pid == _clockPid) _firstClock ??= packet.clock;
    if (!_pictures.isEmpty) {
      if (packet.pictureTime case final time?) {
        if (_compare(_pictures, packet, time)) return _drop(data, at, packet);
        _pictures.isClose ? _unknown = 0 : _unknown++;
      } else if (packet.soundTime case final time?
          when packet.pid == _soundPid) {
        if (_compare(_sounds, packet, time)) return;
      }
    }
    _held.add(Uint8List.sublistView(data, at, at + _size));
    if (_isHopeless) _giveUp();
  }

  /// True once the place of this frame is sure.
  bool _compare(KnownFrames known, TsPacket packet, int time) {
    final place = known.look(packet.mark, time + (_expected ?? 0));
    if (place == null) return false;
    final shift = _signed(place.time - time);
    if (!place.isSure) {
      _guess ??= shift;
      return false;
    }
    _held.clear();
    _startDropping(shift, place.time);
    return true;
  }

  /// The shift of the clocks according to what was asked, or null.
  int? get _expected {
    final (overlap, first, last) = (_overlap, _firstClock, _clock);
    if (overlap == null || first == null || last == null) return null;
    final behind = _behind(first);
    final goesOn = behind > -_halfMinute && behind < overlap + _halfMinute;
    return goesOn ? 0 : _signed(last - overlap - first);
  }

  /// [from] is when the repeated part began.
  void _startDropping(int shift, int from) {
    _searching.stop();
    _shift = shift;
    final span = _signed(_pictures.lastTime - from);
    repeated = Duration(milliseconds: span < 0 ? 0 : span ~/ 90);
    _stage = _Stage.dropping;
  }

  bool get _isHopeless {
    if (_held.length > _mostHeld) return true;
    final clock = _firstClock;
    if (clock == null) return false;
    if (_pictures.isEmpty) return true;
    final isLater = _behind(clock) <= 0;
    return _overlap == null && isLater && _unknown >= _mostUnknown ||
        _searching.elapsed > _longest;
  }

  /// No sure place: the best guess, otherwise the clock says whether the answer
  /// repeats something.
  void _giveUp() {
    _searching.stop();
    final held = _held.takeBytes();
    final clock = _firstClock;
    final behind = clock == null || _clock == null ? -1 : _behind(clock);
    if (_guess ?? _expected case final shift?) {
      _startDropping(shift, (clock ?? 0) + shift);
    } else if (behind >= 0 && behind < _furthest) {
      repeated = Duration(milliseconds: behind ~/ 90);
      _stage = _Stage.byClock;
    } else {
      _stage = _Stage.flowing;
    }
    for (var at = 0; at < held.length; at += _size) {
      _take(held, at);
    }
    _flush(held);
  }

  /// In the last picture received, which may be cut: only its missing packets.
  void _finish(Uint8List data, int at, TsPacket packet) {
    final pid = packet.pid;
    final left = _left[pid] ?? 0;
    if (left > 0) {
      left == 1 ? _left.remove(pid) : _left[pid] = left - 1;
      if (_left.isEmpty) _stage = _Stage.flowing;
      return;
    }
    if (packet.pictureTime != null) _stage = _Stage.flowing;
    _keep(data, at, packet);
  }

  void _keep(Uint8List data, int at, TsPacket packet) {
    final pid = packet.pid;
    if (pid != TsPacket.nothing) {
      if (_shift != 0) packet.shift(_shift);
      if (packet.hasPayload) _count(packet, pid);
      if (packet.clock case final clock? when pid == (_clockPid ??= pid)) {
        _clock = clock;
      }
      if (packet.pictureTime case final time?) {
        if (!_pictures.isEmpty) {
          final step = _signed(time - _pictures.lastTime);
          if (step > 0 && step < _pictureGap) _span += step;
        }
        _pictures.add(packet.mark, time);
        _since = {};
      } else if (packet.soundTime case final time?
          when pid == (_soundPid ??= pid)) {
        _sounds.add(packet.mark, time);
      }
      _since[pid] = (_since[pid] ?? 0) + 1;
    }
    if (_run + _length != at) {
      _flush(data);
      _run = at;
    }
    _length += _size;
  }

  void _flush(Uint8List data) {
    if (_length > 0) _out.add(Uint8List.sublistView(data, _run, _run + _length));
    _length = 0;
  }

  /// Packets of each kind are numbered: a jump would damage a picture.
  void _count(TsPacket packet, int pid) {
    if (_joined) {
      final shift = _counterShifts[pid] ??= switch (_counters[pid]) {
        final last? => last + 1 - packet.counter,
        null => 0,
      };
      if (shift != 0) packet.counter = packet.counter + shift;
    }
    _counters[pid] = packet.counter;
  }

  /// Positive when [clock] was already received.
  int _behind(int clock) => _signed((_clock ?? clock) - clock);

  static int _signed(int span) {
    const half = TsPacket.turn ~/ 2;
    return (span + half) % TsPacket.turn - half;
  }

  /// Three packets in a row, or null.
  static int? _findStart(Uint8List data, int from) {
    for (var at = from; at + 2 * _size < data.length; at++) {
      if (data[at] == TsPacket.sync &&
          data[at + _size] == TsPacket.sync &&
          data[at + 2 * _size] == TsPacket.sync) {
        return at;
      }
    }
    return null;
  }

  /// A copy unless [then] can be changed in place.
  static Uint8List _join(Uint8List first, List<int> then) {
    if (first.isEmpty && then is Uint8List) return then;
    return Uint8List(first.length + then.length)
      ..setAll(0, first)
      ..setAll(first.length, then);
  }
}
