/// A guide entry. Times are in UTC.
class Programme {
  const Programme({
    required this.guideId,
    required this.title,
    required this.start,
    required this.stop,
    this.description,
  });

  final String guideId;
  final String title;
  final DateTime start;
  final DateTime stop;
  final String? description;

  bool isOnAirAt(DateTime time) => !time.isBefore(start) && time.isBefore(stop);

  /// The guide may have been read again: only the moment counts.
  bool isSame(Programme? other) =>
      other != null && start.isAtSameMomentAs(other.start);

  Duration get length => stop.difference(start);

  /// The same programme at another time.
  Programme shift(Duration offset) => Programme(
        guideId: guideId,
        title: title,
        start: start.add(offset),
        stop: stop.add(offset),
        description: description,
      );

  /// The programme, ended earlier.
  Programme until(DateTime end) => Programme(
        guideId: guideId,
        title: title,
        start: start,
        stop: end,
        description: description,
      );

  /// What is left of the programme after [from].
  Programme after(Duration from) => Programme(
        guideId: guideId,
        title: title,
        start: start.add(from),
        stop: stop,
        description: description,
      );

  double progressAt(DateTime time) {
    final total = stop.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (time.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }
}
