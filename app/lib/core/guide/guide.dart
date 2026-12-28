import '../models/library_channel.dart';
import '../models/programme.dart';
import 'known_guide.dart';
import 'one_at_a_time.dart';

/// Programmes sorted by time, looked up by channel.
class Guide {
  final Map<String, List<Programme>> _own = {};

  /// For the sources that have no guide of their own.
  final Map<String, List<Programme>> _shared = {};

  /// By channel: what was asked for it alone.
  final Map<String, List<Programme>> _single = {};

  bool get isEmpty => _own.isEmpty;

  void add(String sourceId, Iterable<Programme> programmes, Duration offset) {
    final touched = <List<Programme>>{};
    for (final programme in programmes) {
      final id = programme.guideId.toLowerCase();
      final list = _own['$sourceId/$id'] ??= [];
      list.add(offset == Duration.zero ? programme : programme.shift(offset));
      _shared[id] ??= list;
      touched.add(list);
    }
    touched.forEach(keepOneAtATime);
  }

  List<Programme> of(LibraryChannel? item) {
    if (item == null) return const [];
    return _single[item.key] ?? _listed(item);
  }

  List<Programme> _listed(LibraryChannel item) {
    final id = item.channel.guideId?.toLowerCase();
    if (id == null) return const [];
    return _own['${item.sourceId}/$id'] ?? _shared[id] ?? const [];
  }

  /// True when nothing is announced from [time] on.
  bool lacks(LibraryChannel item, DateTime time) =>
      _endsBefore(of(item), time);

  /// The lists are in order, one programme at a time: the last one tells.
  static bool _endsBefore(List<Programme> programmes, DateTime time) =>
      programmes.isEmpty || !programmes.last.stop.isAfter(time);

  /// Gives [item] its own programmes, when the guide announces nothing for it.
  void fill(LibraryChannel item, List<Programme> programmes, Duration offset) {
    final listed = _listed(item);
    if (!_endsBefore(listed, DateTime.now().toUtc())) return;
    final all = withKnown([for (final p in programmes) p.shift(offset)], listed);
    keepOneAtATime(all);
    _single[item.key] = all;
  }

  Programme? onAir(LibraryChannel? item, DateTime time) =>
      upcoming(item, time).where((p) => p.isOnAirAt(time)).firstOrNull;

  /// Programmes that overlap [from]..[to], for one row of the grid.
  List<Programme> between(LibraryChannel? item, DateTime from, DateTime to) => [
        for (final p in of(item))
          if (p.stop.isAfter(from) && p.start.isBefore(to)) p,
      ];

  /// Current and following programmes.
  Iterable<Programme> upcoming(LibraryChannel? item, DateTime time) =>
      of(item).where((p) => p.stop.isAfter(time));
}
