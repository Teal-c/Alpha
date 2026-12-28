import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/guide/programme_days.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../layers/programmes_column.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../options/options_panel.dart';
import '../alpha_theme.dart';
import 'phone_head.dart';

/// The programmes of a channel, day by day: to watch again, or to be told of.
class PhoneProgrammes extends StatefulWidget {
  const PhoneProgrammes({
    super.key,
    required this.actions,
    required this.item,
    required this.replay,
    required this.now,
    this.header = 'Voir les chaînes',
    required this.onHeader,
  });

  final ChannelActions actions;
  final LibraryChannel item;

  /// The past programme on the picture.
  final Programme? replay;
  final DateTime now;

  /// What a tap on the name of the channel does.
  final String header;
  final VoidCallback onHeader;

  @override
  State<PhoneProgrammes> createState() => _PhoneProgrammesState();
}

class _PhoneProgrammesState extends State<PhoneProgrammes> {
  static const _dayWidth = 128.0;

  late final _days = ScrollController(initialScrollOffset: _offset);

  /// Where the list was sent, or null for the programme on the picture.
  Programme? _programme;

  ProgrammeDays get _list =>
      ProgrammeDays(widget.actions.library.programmesOf(widget.item));

  double get _offset {
    final list = _list;
    final day = ProgrammeDays.dayOf(widget.replay?.start ?? widget.now);
    return (list.days.indexOf(day) - 1).clamp(0, 1 << 20) * _dayWidth;
  }

  @override
  void didUpdateWidget(PhoneProgrammes old) {
    super.didUpdateWidget(old);
    final other = old.item.key != widget.item.key;
    if (other || !(widget.replay?.isSame(old.replay) ?? old.replay == null)) {
      _programme = null;
    }
  }

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final shown = _programme ?? widget.replay ?? list.at(widget.now);
    final day = shown == null ? null : ProgrammeDays.dayOf(shown.start);
    return Column(
      children: [
        if (list.days.length > 1)
          SizedBox(
            height: 40,
            child: ListView.builder(
              controller: _days,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemExtent: _dayWidth,
              itemCount: list.days.length,
              itemBuilder: (_, index) => Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 4),
                child: PhoneChip(
                  dayName(list.days[index], widget.now),
                  chosen: list.days[index] == day,
                  onTap: () => setState(
                    () => _programme =
                        list.firstOf(list.days[index], widget.now),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: ProgrammesColumn(
            item: widget.item,
            list: list,
            selected: shown,
            watched: widget.replay,
            lit: false,
            now: widget.now,
            agenda: widget.actions.agenda,
            group: widget.header,
            onHeader: widget.onHeader,
            onTap: (programme) => widget.actions.openProgramme(
              context,
              widget.item,
              programme,
              widget.now,
            ),
            onOptions: (programme) => unawaited(
              widget.actions.showChannel(context, widget.item, programme),
            ),
          ),
        ),
      ],
    );
  }
}

/// Nothing watched yet: there is no channel to tell about.
class NoProgramme extends StatelessWidget {
  const NoProgramme({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Ouvrez une chaîne pour voir ses programmes, passés et à venir.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, color: Tone.soft),
        ),
      );
}

/// Those of a channel that is not on the picture.
Future<void> showPhoneProgrammes(
  BuildContext context,
  ChannelActions actions,
  LibraryChannel item,
) =>
    showSidePanel(context, (context) {
      void close() => Navigator.of(context).pop();
      return ListenableBuilder(
        listenable: Listenable.merge([actions.library, actions.agenda]),
        builder: (_, _) => PhoneProgrammes(
          actions: ChannelActions(
            library: actions.library,
            agenda: actions.agenda,
            play: (item, [replay]) {
              close();
              actions.play(item, replay);
            },
            search: actions.search,
            settings: actions.settings,
          ),
          item: item,
          replay: null,
          now: DateTime.now().toUtc(),
          header: 'Fermer',
          onHeader: close,
        ),
      );
    });
