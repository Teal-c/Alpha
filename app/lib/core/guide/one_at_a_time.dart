import '../models/programme.dart';

/// Leaves one programme at each moment in the list of a channel.
///
/// Guides often announce the same slot twice, some minutes apart: drawn on
/// each other, one would hide the other.
void keepOneAtATime(List<Programme> programmes) {
  programmes.sort((a, b) {
    final order = a.start.compareTo(b.start);
    return order != 0 ? order : a.stop.compareTo(b.stop);
  });
  final kept = <Programme>[];
  for (final next in programmes) {
    final last = kept.lastOrNull;
    if (last == null || !next.start.isBefore(last.stop)) {
      kept.add(next);
    } else if (_isSameSlot(last, next)) {
      final tells = last.description?.isNotEmpty ?? false;
      if (!tells && next.description != null) kept.last = next;
    } else {
      // The one that begins ends the one before.
      kept.removeLast();
      if (last.start.isBefore(next.start)) kept.add(last.until(next.start));
      kept.add(next);
    }
  }
  programmes
    ..clear()
    ..addAll(kept);
}

/// True when they share most of their time.
bool _isSameSlot(Programme a, Programme b) {
  final stop = a.stop.isBefore(b.stop) ? a.stop : b.stop;
  final longest = a.length > b.length ? a.length : b.length;
  return stop.difference(b.start) * 2 >= longest;
}
