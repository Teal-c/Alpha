import '../around.dart';
import '../models/programme.dart';

/// One line of the list: a programme, or the day that begins.
typedef DayLine = ({DateTime day, Programme? programme});

/// The programmes of a channel in one list, cut by days of this device.
class ProgrammeDays {
  ProgrammeDays(this.programmes) {
    for (final programme in programmes) {
      final day = dayOf(programme.start);
      if (days.lastOrNull != day) {
        days.add(day);
        lines.add((day: day, programme: null));
      }
      lines.add((day: day, programme: programme));
    }
  }

  final List<Programme> programmes;
  final List<DayLine> lines = [];
  final List<DateTime> days = [];

  static DateTime dayOf(DateTime time) {
    final local = time.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// The line of [programme], also when the guide was read again since.
  int lineOf(Programme? programme) => programme == null
      ? -1
      : lines.indexWhere(
          (l) => l.programme?.start.isAtSameMomentAs(programme.start) ?? false,
        );

  /// On the air, or the closest one to come, or the last one known.
  Programme? at(DateTime now) =>
      programmes.where((p) => p.stop.isAfter(now)).firstOrNull ??
      programmes.lastOrNull;

  /// The programme [step] further than [from]: see [around].
  Programme? beside(Programme from, int step, {bool held = false}) {
    final index = programmes
        .indexWhere((p) => p.start.isAtSameMomentAs(from.start));
    if (index < 0) return null;
    return programmes[around(index, step, programmes.length, held: held)];
  }

  /// Another day: from its first programme, or from now for today.
  Programme? besideDay(
    Programme from,
    int step,
    DateTime now, {
    bool held = false,
  }) {
    final index = days.indexOf(dayOf(from.start));
    final next = around(index, step, days.length, held: held);
    return index < 0 || next == index ? null : firstOf(days[next], now);
  }

  Programme? firstOf(DateTime day, DateTime now) => day == dayOf(now)
      ? at(now)
      : programmes.where((p) => dayOf(p.start) == day).firstOrNull;
}
