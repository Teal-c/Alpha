/// The last pictures, or the last sounds, received from a stream, to find them
/// again in a new answer of the server.
class KnownFrames {
  /// More than two minutes, at 50 a second.
  static const _most = 8000;

  /// Frames alike in a row before the place is sure.
  static const _enough = 3;

  final List<int> _marks = [];
  final List<int> _times = [];
  List<int> _places = const [];
  int _row = 0;

  bool get isEmpty => _marks.isEmpty;
  int get lastTime => _times.last;

  /// True when the last frame looked at may be a known one.
  bool get isClose => _places.isNotEmpty;

  void add(int mark, int time) {
    _marks.add(mark);
    _times.add(time);
    if (_marks.length < _most + 1000) return;
    _marks.removeRange(0, 1000);
    _times.removeRange(0, 1000);
  }

  void startSearch() {
    _places = const [];
    _row = 0;
  }

  /// The time first received for the frame [mark], the next one of the new
  /// answer. Not [isSure] when several places are alike, as in a still image:
  /// the closest to [time] is then the best guess.
  ({int time, bool isSure})? look(int mark, int time) {
    final next = [
      for (final place in _places)
        if (place + 1 < _marks.length && _marks[place + 1] == mark) place + 1,
    ];
    if (next.isEmpty) {
      _row = 1;
      _places = [
        for (final (place, known) in _marks.indexed)
          if (known == mark) place,
      ];
    } else {
      _row++;
      _places = next;
    }
    if (_row < _enough || _places.isEmpty) return null;
    final closest = _places.reduce((a, b) =>
        (_times[a] - time).abs() <= (_times[b] - time).abs() ? a : b);
    return (
      time: _times[closest],
      isSure: _places.length == 1 || _times[closest] == time,
    );
  }
}
