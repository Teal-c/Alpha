import 'package:material_ui/material_ui.dart';

import '../../core/agenda.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/sources/catchup_url.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../widgets/channel_logo.dart';

const guideChannelWidth = 330.0;

/// Around the picture, at the top left of the guide.
const guidePictureGap = 20.0;
const pixelsPerMinute = 7.0;

/// Hours above the grid, with the current time marked.
class GuideHours extends StatelessWidget {
  const GuideHours({super.key, required this.origin, required this.now});

  final DateTime origin;
  final DateTime now;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, size) {
          const half = 30;
          final first = origin.add(
            Duration(minutes: (half - origin.minute % half) % half),
          );
          final count = size.maxWidth ~/ (half * pixelsPerMinute) + 1;
          return ClipRect(
            child: Stack(
              children: [
                for (var i = 0; i < count; i++)
                  if (first.add(Duration(minutes: i * half)) case final time)
                    Positioned(
                      left: time.difference(origin).inSeconds /
                              60 *
                              pixelsPerMinute +
                          6,
                      top: 6,
                      child: Text(
                        clock(time),
                        style: const TextStyle(fontSize: 16, color: Tone.soft),
                      ),
                    ),
              ],
            ),
          );
        },
      );
}

class GuideRow extends StatelessWidget {
  const GuideRow({
    super.key,
    required this.agenda,
    required this.item,
    required this.programmes,
    required this.origin,
    required this.now,
    required this.number,
    required this.favourite,
    required this.playing,
    this.watched,
    required this.selected,
    required this.rowSelected,
    required this.onTap,
    required this.onOptions,
  });

  final Agenda agenda;
  final LibraryChannel item;
  final List<Programme> programmes;
  final DateTime origin;
  final DateTime now;

  /// Null when the numbers are hidden.
  final String? number;
  final bool favourite;
  final bool playing;

  /// The past programme on the picture, when it is on this channel.
  final Programme? watched;
  final Programme? selected;
  final bool rowSelected;
  final ValueChanged<Programme?> onTap;
  final ValueChanged<Programme?> onOptions;

  double _x(DateTime time) =>
      time.difference(origin).inSeconds / 60 * pixelsPerMinute;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          SizedBox(width: guideChannelWidth, child: _channel()),
          Expanded(
            child: ClipRect(
              child: Stack(
                children: [
                  if (programmes.isEmpty) _blank(),
                  for (final programme in programmes) _cell(programme),
                  Positioned(
                    left: _x(now),
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: Container(
                        width: 1.5,
                        color: Tone.accent.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );

  Widget _channel() => InkWell(
        canRequestFocus: false,
        onTap: () => onTap(null),
        onLongPress: () => onOptions(null),
        onSecondaryTap: () => onOptions(null),
        child: Padding(
          padding: const EdgeInsets.only(left: 14, right: 10),
          child: Row(
            children: [
              if (number case final number?)
                SizedBox(
                  width: 44,
                  child: Text(
                    number,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 17,
                      color: playing ? Tone.accent : Tone.soft,
                    ),
                  ),
                ),
              ChannelBadge(item, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight:
                        rowSelected ? FontWeight.w600 : FontWeight.w400,
                    color: playing ? Tone.accent : Tone.text,
                  ),
                ),
              ),
              for (final (shown, icon, color) in [
                (playing, Icons.play_arrow_rounded, Tone.accent),
                (favourite, Icons.star_rounded, Tone.soft),
                (item.channel.catchup != null, Icons.history_rounded, Tone.soft),
              ])
                if (shown)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(icon, size: 18, color: color),
                  ),
            ],
          ),
        ),
      );

  Widget _blank() => Positioned.fill(
        child: GestureDetector(
          onTap: () => onTap(null),
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: rowSelected ? Tone.lit : Tone.panel,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              'Pas de programme annoncé',
              style: TextStyle(color: rowSelected ? Tone.onLit : Tone.soft),
            ),
          ),
        ),
      );

  Widget _cell(Programme programme) {
    final left = _x(programme.start);
    final width = _x(programme.stop) - left;
    final lit = identical(programme, selected);
    final past = !programme.stop.isAfter(now);
    final replay = past && canReplay(item.channel, programme, now);
    final faded = past && !replay;
    final onPicture = programme.isSame(watched);
    final mark = onPicture
        ? Icons.play_arrow_rounded
        : agenda.planFor(item, programme) != null
            ? Icons.notifications_none_rounded
            : replay
                ? Icons.history_rounded
                : null;
    // The row under the arrows stands out, its programme even more.
    final color = lit
        ? Tone.lit
        : rowSelected
            ? Tone.line
            : programme.isOnAirAt(now)
                ? Tone.raised
                : Tone.panel;
    // The title stays readable when the programme began before the window.
    final inset = left < 0 ? -left : 0.0;
    final shown = width - inset;
    return Positioned(
      left: left,
      width: width,
      top: 0,
      bottom: 0,
      child: Semantics(
        button: true,
        selected: lit,
        label: '${programme.title}, ${timeRange(programme)}'
            '${onPicture ? ', en cours de lecture' : ''}',
        excludeSemantics: true,
        onTap: () => onTap(programme),
        child: GestureDetector(
          onTap: () => onTap(programme),
          onLongPress: () => onOptions(programme),
          onSecondaryTap: () => onOptions(programme),
          child: Container(
            margin: const EdgeInsets.all(1.5),
            // Too short for a title: a plain block.
            padding: shown < 40
                ? EdgeInsets.zero
                : EdgeInsets.only(left: 12 + inset, right: 6),
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.hardEdge,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(5),
            ),
            child: shown < 40
                ? null
                : Row(
                    children: [
                      if (mark != null && shown > 90)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(
                            mark,
                            size: 16,
                            color: lit
                                ? Tone.onLit
                                : mark == Icons.history_rounded
                                    ? Tone.soft
                                    : Tone.accent,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          programme.title,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.fade,
                          style: TextStyle(
                            fontSize: 17,
                            color: lit
                                ? Tone.onLit
                                : onPicture
                                    ? Tone.accent
                                    : faded
                                    ? Tone.soft
                                    : Tone.text,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
