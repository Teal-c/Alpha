import 'dart:async';

import '../core/library.dart';
import '../core/settings.dart';

/// Counts the time spent on each channel: it becomes a recent one only after
/// a while. Going away and coming back adds up; a pause does not count.
class WatchTime {
  WatchTime(this._library, this._watching) {
    _timer = Timer.periodic(tick, (_) => count());
  }

  static const tick = Duration(seconds: 5);

  final Library _library;

  /// The channel on the picture now, or null when nothing moves.
  final LibraryChannel? Function() _watching;
  late final Timer _timer;
  final _spent = <String, Duration>{};
  String? _last;

  Duration get _wanted =>
      Duration(minutes: _library.settings[Setting.recentAfter]);

  /// A channel has just been asked for.
  void opened(LibraryChannel item) {
    if (_wanted > Duration.zero) return;
    _library
      ..rememberLast(item)
      ..remember(item);
  }

  /// Called at each [tick].
  void count() {
    final item = _watching();
    final stays = item != null && item.key == _last;
    _last = item?.key;
    // Only passing by.
    if (!stays) return;
    _library.rememberLast(item);
    final spent = _spent[item.key] = (_spent[item.key] ?? Duration.zero) + tick;
    // Already a recent one: watched again, it stays.
    if (_library.isRecent(item) || spent >= _wanted) {
      _library.remember(item);
      _spent.remove(item.key);
    }
  }

  void dispose() => _timer.cancel();
}
