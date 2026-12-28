import 'package:material_ui/material_ui.dart';

import '../messages.dart';
import '../alpha_theme.dart';

/// The days of the guide, to go back faster than one programme at a time.
class DaysColumn extends StatelessWidget {
  const DaysColumn({
    super.key,
    required this.days,
    required this.selected,
    required this.lit,
    required this.now,
    required this.onTap,
  });

  static const width = 118.0;

  final List<DateTime> days;
  final DateTime? selected;

  /// True when the arrows act on this column.
  final bool lit;
  final DateTime now;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [for (final day in days) _day(day)],
          ),
        ),
      );

  Widget _day(DateTime day) {
    final open = day == selected;
    final chosen = open && lit;
    final name = dayName(day, now);
    return Semantics(
      button: true,
      selected: open,
      child: InkWell(
        canRequestFocus: false,
        onTap: () => onTap(day),
        child: Container(
          height: 44,
          margin: const EdgeInsets.fromLTRB(0, 3, 10, 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: chosen
                ? Tone.lit
                : open
                    ? Tone.raised
                    : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            name,
            maxLines: 1,
            style: TextStyle(
              fontSize: 15,
              color: chosen
                  ? Tone.onLit
                  : name == 'Aujourd’hui'
                      ? Tone.accent
                      : Tone.text,
            ),
          ),
        ),
      ),
    );
  }
}
