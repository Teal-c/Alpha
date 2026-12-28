import 'dart:math';

/// The channels watched long enough, the latest first, with when.
class Recents {
  /// A key without a date, from an older version, counts from [now].
  Recents(Iterable<String> keys, Map<String, int> dates, DateTime now)
      : keys = [...keys.take(_most)],
        _dates = {
          for (final key in keys.take(_most))
            key: dates[key] ?? now.millisecondsSinceEpoch,
        };

  static const _most = 50;

  final List<String> keys;

  final Map<String, int> _dates;

  /// Milliseconds since 1970, by key. Always in the order of [keys]: the
  /// account compares what is written.
  Map<String, int> get dates => {for (final key in keys) key: _dates[key]!};

  void add(String key, DateTime at) {
    keys
      ..remove(key)
      ..insert(0, key);
    _dates[key] = at.millisecondsSinceEpoch;
    for (final old in keys.sublist(min(_most, keys.length))) {
      _dates.remove(old);
    }
    if (keys.length > _most) keys.length = _most;
  }

  /// Those of the last [hours], or all of them for 0. The others are not
  /// removed: another device may show them longer.
  Iterable<String> within(int hours, DateTime now) {
    if (hours == 0) return keys;
    final oldest = now.subtract(Duration(hours: hours)).millisecondsSinceEpoch;
    return keys.where((key) => _dates[key]! > oldest);
  }

  Duration? age(String key, DateTime now) => switch (_dates[key]) {
        final at? => now.difference(DateTime.fromMillisecondsSinceEpoch(at)),
        null => null,
      };

  void keepOnly(String? key) {
    keys.removeWhere((k) => k != key);
    _dates.removeWhere((k, _) => k != key);
  }

  Recents moved(String Function(String) name) => Recents(
        keys.map(name),
        {for (final e in _dates.entries) name(e.key): e.value},
        DateTime.now(),
      );
}
