import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/sources/catchup_url.dart';
import '../messages.dart';
import '../alpha_theme.dart';
import 'pane.dart';

/// When a programme is on, and whether it can be seen again.
class ProgrammeWhen extends StatelessWidget {
  const ProgrammeWhen({
    super.key,
    required this.item,
    required this.programme,
    required this.now,
    this.narrow = false,
    this.watched = false,
    this.size = 17,
  });

  final LibraryChannel item;
  final Programme? programme;
  final DateTime now;
  final bool narrow;

  /// True for the past programme on the picture.
  final bool watched;
  final double size;

  TextStyle get _small => TextStyle(fontSize: size, color: Tone.soft);

  @override
  Widget build(BuildContext context) {
    final programme = this.programme;
    if (programme == null) return Text(item.name, style: _small);
    final live = programme.isOnAirAt(now);
    final day = dayName(programme.start, now);
    return Row(
      children: [
        Flexible(
          child: Text(
            '${live || day == 'Aujourd’hui' ? '' : '$day, '}'
            '${timeRange(programme)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _small,
          ),
        ),
        const SizedBox(width: 14),
        if (live && !narrow) ...[
          SizedBox(
            width: 56,
            child: ProgressLine(programme.progressAt(now), color: Tone.text),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: Text(
              'encore ${programme.stop.difference(now).inMinutes + 1} min',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _small,
            ),
          ),
        ] else if (!live)
          Text(
            programme.start.isAfter(now)
                ? 'À venir'
                : watched
                    ? 'En cours de lecture'
                    : canReplay(item.channel, programme, now)
                    ? 'À revoir'
                    : 'Terminé',
            style: _small.copyWith(color: Tone.accent),
          ),
      ],
    );
  }
}
