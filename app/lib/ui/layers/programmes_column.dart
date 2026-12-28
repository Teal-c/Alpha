import 'package:material_ui/material_ui.dart';

import '../../core/agenda.dart';
import '../../core/guide/programme_days.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/sources/catchup_url.dart';
import '../messages.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/pane.dart';

/// Everything known of a channel, from the past days to the next ones.
class ProgrammesColumn extends StatefulWidget {
  const ProgrammesColumn({
    super.key,
    required this.item,
    required this.list,
    required this.selected,
    required this.watched,
    required this.lit,
    required this.now,
    required this.agenda,
    required this.group,
    required this.onHeader,
    required this.onTap,
    required this.onOptions,
  });

  final LibraryChannel item;
  final ProgrammeDays list;
  final Programme? selected;

  /// The past programme on the picture.
  final Programme? watched;

  /// True when the arrows act on this column.
  final bool lit;
  final DateTime now;
  final Agenda agenda;
  final String group;
  final VoidCallback onHeader;
  final ValueChanged<Programme> onTap;
  final ValueChanged<Programme> onOptions;

  @override
  State<ProgrammesColumn> createState() => _ProgrammesColumnState();
}

class _ProgrammesColumnState extends State<ProgrammesColumn> {
  static const _height = 46.0;

  final _rows = ScrollController();

  int get _line => widget.list.lineOf(widget.selected);

  @override
  void initState() {
    super.initState();
    _reveal(jump: true);
  }

  @override
  void didUpdateWidget(ProgrammesColumn old) {
    super.didUpdateWidget(old);
    final other = old.item.key != widget.item.key;
    if (other || old.list.lineOf(old.selected) != _line) _reveal(jump: other);
  }

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  /// Once laid out: another channel has another length.
  void _reveal({required bool jump}) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_rows.hasClients || _line < 0) return;
        final position = _rows.position;
        final offset = (_line * _height - position.viewportDimension * 0.42)
            .clamp(0.0, position.maxScrollExtent);
        // A day further, only the end of the way is worth seeing.
        final far = (offset - position.pixels).abs() > _height * 12;
        jump || far
            ? _rows.jumpTo(offset)
            : _rows.animateTo(
                offset,
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
              );
      });

  @override
  Widget build(BuildContext context) => Column(
        children: [
          _header(),
          Expanded(
            child: widget.list.lines.isEmpty
                ? const Center(
                    child: Text(
                      'Pas de programme annoncé.',
                      style: TextStyle(fontSize: 17, color: Tone.soft),
                    ),
                  )
                : ListView.builder(
                    controller: _rows,
                    itemExtent: _height,
                    itemCount: widget.list.lines.length,
                    itemBuilder: (_, index) => _row(widget.list.lines[index]),
                  ),
          ),
        ],
      );

  Widget _header() => InkWell(
        canRequestFocus: false,
        onTap: widget.onHeader,
        child: SizedBox(
          height: 74,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                ChannelBadge(widget.item, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.item.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        widget.group,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: Tone.soft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _row(DayLine line) {
    final programme = line.programme;
    if (programme == null) {
      return Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Text(
          dayName(line.day, widget.now),
          style: TextStyle(fontSize: 16, color: Tone.accent),
        ),
      );
    }
    final lit = widget.lit && identical(programme, widget.selected);
    final live = programme.isOnAirAt(widget.now);
    final watched = programme.isSame(widget.watched);
    final replay =
        !live && canReplay(widget.item.channel, programme, widget.now);
    final gone = !replay && !programme.stop.isAfter(widget.now);
    final color = lit
        ? Tone.onLit
        // One title stands out: the one on the picture.
        : watched || live && widget.watched == null
            ? Tone.accent
            : gone
                ? Tone.soft
                : Tone.text;
    final mark = widget.agenda.planFor(widget.item, programme) != null
        ? Icons.notifications_none_rounded
        : replay && !watched
            ? Icons.history_rounded
            : null;
    return Semantics(
      button: true,
      selected: lit,
      label: '${programme.title}, ${timeRange(programme)}'
          '${watched ? ', en cours de lecture' : ''}',
      excludeSemantics: true,
      onTap: () => widget.onTap(programme),
      child: InkWell(
        canRequestFocus: false,
        onTap: () => widget.onTap(programme),
        onLongPress: () => widget.onOptions(programme),
        onSecondaryTap: () => widget.onOptions(programme),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: lit ? Tone.lit : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 58,
                child: Text(
                  clock(programme.start),
                  style: TextStyle(fontSize: 17, color: color),
                ),
              ),
              Expanded(
                child: Text(
                  programme.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: color),
                ),
              ),
              if (watched) ...[
                const SizedBox(width: 8),
                Icon(
                  Icons.play_arrow_rounded,
                  size: 21,
                  color: lit ? Tone.onLit : Tone.accent,
                ),
              ],
              if (watched && !live)
                Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: PaneTag('Replay', color: Tone.accent),
                ),
              if (live)
                Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: PaneTag('Direct', color: Tone.accent),
                ),
              if (mark != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    mark,
                    size: 19,
                    color: lit ? Tone.onLit : Tone.soft,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
