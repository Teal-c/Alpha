import '../models/programme.dart';

/// Adds to [fresh] what [known] had and it lacks: some servers leave channels
/// out of their guide for a day, or forget the past. What a channel announces
/// now always wins over what it announced before.
List<Programme> withKnown(List<Programme> fresh, List<Programme> known) {
  final starts = <String, DateTime>{};
  for (final p in fresh) {
    final id = p.guideId.toLowerCase();
    final first = starts[id];
    if (first == null || p.start.isBefore(first)) starts[id] = p.start;
  }
  return [
    ...fresh,
    for (final p in known)
      if (starts[p.guideId.toLowerCase()] case final first
          when first == null || !p.stop.isAfter(first))
        p,
  ];
}
