import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/guide/programme_days.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../press.dart';
import '../alpha_theme.dart';
import '../widgets/groups_column.dart';
import '../widgets/slide_to.dart';
import '../widgets/sliding_pane.dart';
import 'channel_row.dart';
import 'days_column.dart';
import 'programme_card.dart';
import 'programmes_column.dart';

/// Where the arrows are, from left to right.
enum ChannelsZone { groups, channels, programmes, days }

/// The channels of the group over the picture, with the programmes of the
/// chosen one. Left: the groups. Right: the programmes, then the days.
class ChannelsLayer extends StatefulWidget {
  const ChannelsLayer({
    super.key,
    required this.actions,
    required this.current,
    required this.replay,
    required this.now,
    required this.onClose,
  });

  final ChannelActions actions;
  final LibraryChannel? current;

  /// The past programme being watched on [current].
  final Programme? replay;
  final DateTime now;
  final VoidCallback onClose;

  @override
  State<ChannelsLayer> createState() => _ChannelsLayerState();
}

class _ChannelsLayerState extends State<ChannelsLayer> {
  static const _rowHeight = 66.0;
  static const _channelsWidth = 400.0;
  static const _programmesWidth = 350.0;
  static const _wideProgrammes = 520.0;
  static const _cardWidth = 460.0;

  /// Narrower than this, the card says nothing worth reading.
  static const _leastCard = 280.0;

  final _keys = FocusNode(debugLabel: 'channels');
  final _ok = Press();
  late final ScrollController _rows;
  ChannelsZone _zone = ChannelsZone.channels;
  int _index = 0;

  /// The programme chosen, or null for the one being watched, else on now.
  Programme? _programme;

  Library get library => widget.actions.library;
  LibraryChannel? get _selected => library.visible.elementAtOrNull(_index);
  ProgrammeDays get _list => ProgrammeDays(library.programmesOf(_selected));

  Programme? get _watched =>
      _selected?.key == widget.current?.key ? widget.replay : null;

  /// The guide may have been read again: the same moment, in the new list.
  Programme? _chosen(ProgrammeDays list) {
    final line = list.lineOf(_programme ?? _watched);
    return line < 0 ? list.at(widget.now) : list.lines[line].programme;
  }

  int get _currentIndex {
    final found =
        library.visible.indexWhere((c) => c.key == widget.current?.key);
    return found < 0 ? 0 : found;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
    _index = _currentIndex;
    _rows = ScrollController(
      initialScrollOffset: (_index - 3).clamp(0, 1 << 30) * _rowHeight,
    );
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    super.dispose();
  }

  void _toZone(ChannelsZone zone) => setState(() => _zone = zone);

  void _select(int index) {
    if (library.visible.isEmpty) return;
    setState(() {
      if (index != _index) _programme = null;
      _index = index;
    });
    if (!_rows.hasClients) return;
    final view = _rows.position.viewportDimension;
    _rows.slideTo((_index + 0.5) * _rowHeight - view / 2);
  }

  void _entered() {
    setState(() {
      _index = _currentIndex;
      _programme = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _select(_index);
    });
  }

  void _moveGroup(int step, bool held) {
    library.showBeside(step, held: held);
    _entered();
  }

  void _moveProgramme(int step, bool held) {
    final list = _list;
    final from = _chosen(list);
    if (from == null) return;
    final next = _zone == ChannelsZone.days
        ? list.besideDay(from, step.sign, widget.now, held: held)
        : list.beside(from, step, held: held);
    if (next != null) setState(() => _programme = next);
  }

  void _move(int step, bool held) => switch (_zone) {
        ChannelsZone.groups => _moveGroup(step, held),
        ChannelsZone.channels =>
          _select(around(_index, step, library.visible.length, held: held)),
        _ => _moveProgramme(step, held),
      };

  void _left() {
    if (_zone.index > 0) _toZone(ChannelsZone.values[_zone.index - 1]);
  }

  void _right() {
    final last = _zone == ChannelsZone.days ||
        _zone == ChannelsZone.channels && _list.lines.isEmpty;
    if (!last) _toZone(ChannelsZone.values[_zone.index + 1]);
  }

  void _open(LibraryChannel item, Programme programme) {
    // Already on the picture: it goes on.
    if (programme.isSame(_watched) && !programme.isOnAirAt(widget.now)) {
      return widget.onClose();
    }
    widget.actions.openProgramme(context, item, programme, widget.now);
  }

  void _activate() {
    final item = _selected;
    switch (_zone) {
      case ChannelsZone.groups:
        _toZone(ChannelsZone.channels);
      case ChannelsZone.channels:
        if (item != null) widget.actions.play(item);
      case ChannelsZone.programmes:
        final programme = _chosen(_list);
        if (item != null && programme != null) _open(item, programme);
      case ChannelsZone.days:
        _toZone(ChannelsZone.programmes);
    }
  }

  void _showOptions([LibraryChannel? other]) {
    final item = other ?? _selected;
    if (item == null || _zone == ChannelsZone.groups) return;
    widget.actions.showChannel(
      context,
      item,
      _zone == ChannelsZone.channels
          ? library.onAir(item, widget.now)
          : _chosen(_list),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _ok.handle(event, short: _activate, long: _showOptions);
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (Press.isBack(key)) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    final held = event is KeyRepeatEvent;
    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _move(-1, held);
      case LogicalKeyboardKey.arrowDown:
        _move(1, held);
      case LogicalKeyboardKey.pageUp || LogicalKeyboardKey.channelUp:
        _move(-8, held);
      case LogicalKeyboardKey.pageDown || LogicalKeyboardKey.channelDown:
        _move(8, held);
      // Held, an arrow stops at the next column.
      case LogicalKeyboardKey.arrowLeft:
        if (event is KeyDownEvent) _left();
      case LogicalKeyboardKey.arrowRight:
        if (event is KeyDownEvent) _right();
      case LogicalKeyboardKey.keyF:
        if (_selected case final item?) library.toggleFavourite(item);
      case LogicalKeyboardKey.keyM || LogicalKeyboardKey.contextMenu:
        _showOptions();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: LayoutBuilder(builder: _columns),
      );

  Widget _columns(BuildContext context, BoxConstraints size) {
    final item = _selected;
    final list = _list;
    final chosen = _chosen(list);
    final inside = _zone.index >= ChannelsZone.programmes.index;
    final beside = inside
        ? _wideProgrammes + DaysColumn.width
        : _channelsWidth + _programmesWidth;
    final room = (size.maxWidth - beside).clamp(0.0, _cardWidth);
    // Among the channels, the card tells what is on now, or being watched.
    final told = inside || _watched != null
        ? chosen
        : library.onAir(item, widget.now);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidingPane(
          shown: _zone == ChannelsZone.groups,
          width: GroupsColumn.width,
          child: Material(
            type: MaterialType.transparency,
            child: GroupsColumn(
              entries: groupEntries(library),
              selected: library.shelves.indexOf(library.shelf),
              lit: _zone == ChannelsZone.groups,
              onSelect: (index) {
                library.show(library.shelves[index]);
                _entered();
              },
            ),
          ),
        ),
        SlidingPane(
          shown: !inside,
          width: _channelsWidth,
          child: Material(
            color: Tone.ground.withValues(alpha: 0.96),
            child: Column(
              children: [_header(), Expanded(child: _channels())],
            ),
          ),
        ),
        if (item != null)
          SlidingPane(
            shown: _zone != ChannelsZone.groups,
            width: inside ? _wideProgrammes : _programmesWidth,
            from: Alignment.centerLeft,
            child: Material(
              color: Tone.ground.withValues(alpha: 0.9),
              child: ProgrammesColumn(
                item: item,
                list: list,
                selected: chosen,
                watched: _watched,
                lit: _zone == ChannelsZone.programmes,
                now: widget.now,
                agenda: widget.actions.agenda,
                group: openShelfName(library),
                onHeader: () => _toZone(
                  inside ? ChannelsZone.channels : ChannelsZone.programmes,
                ),
                onTap: (programme) => _open(item, programme),
                onOptions: (programme) =>
                    widget.actions.showChannel(context, item, programme),
              ),
            ),
          ),
        SlidingPane(
          shown: inside,
          width: DaysColumn.width,
          from: Alignment.centerLeft,
          child: Material(
            color: Tone.ground.withValues(alpha: 0.9),
            child: DaysColumn(
              days: list.days,
              selected:
                  chosen == null ? null : ProgrammeDays.dayOf(chosen.start),
              lit: _zone == ChannelsZone.days,
              now: widget.now,
              onTap: (day) => setState(() {
                _zone = ChannelsZone.programmes;
                _programme = list.firstOf(day, widget.now);
              }),
            ),
          ),
        ),
        if (item != null &&
            told != null &&
            _zone != ChannelsZone.groups &&
            room >= _leastCard)
          SizedBox(
            width: room,
            child: IgnorePointer(
              child: ProgrammeCard(
                item: item,
                programme: told,
                watched: told.isSame(_watched),
                now: widget.now,
              ),
            ),
          ),
      ],
    );
  }

  Widget _header() => InkWell(
        canRequestFocus: false,
        onTap: () => _toZone(
          _zone == ChannelsZone.groups
              ? ChannelsZone.channels
              : ChannelsZone.groups,
        ),
        child: SizedBox(
          height: 74,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 18, 0),
            child: Row(
              children: [
                Icon(Icons.chevron_left_rounded, color: Tone.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    openShelfName(library),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  clock(widget.now),
                  style: const TextStyle(fontSize: 17, color: Tone.soft),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _channels() {
    if (library.visible.isEmpty) {
      return Center(
        child: Text(
          library.loading ? 'Les chaînes se chargent…' : 'Aucune chaîne ici.',
          style: const TextStyle(fontSize: 18, color: Tone.soft),
        ),
      );
    }
    return ListView.builder(
      controller: _rows,
      itemExtent: _rowHeight,
      itemCount: library.visible.length,
      itemBuilder: (_, index) {
        final item = library.visible[index];
        return ChannelRow(
          library: library,
          item: item,
          programme: library.onAir(item, widget.now),
          now: widget.now,
          lit: index == _index && _zone == ChannelsZone.channels,
          playing: item.key == widget.current?.key,
          onTap: () => widget.actions.play(item),
          onOptions: () => widget.actions.showChannel(
            context,
            item,
            library.onAir(item, widget.now),
          ),
        );
      },
    );
  }
}
