import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/guide/guide_loader.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/settings.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../options/group_options.dart';
import '../options/options_panel.dart';
import '../press.dart';
import '../widgets/groups_column.dart';
import '../widgets/main_menu.dart';
import '../widgets/slide_to.dart';
import 'guide_details.dart';
import 'guide_grid.dart';

enum GuideZone { menu, groups, grid }

/// The centre of Alpha. From right to left: programmes, channels, groups,
/// main menu. Groups and menu push the page, the picture with it.
class GuideLayer extends StatefulWidget {
  const GuideLayer({
    super.key,
    required this.actions,
    required this.menu,
    required this.current,
    required this.replay,
    required this.now,
    required this.headerHeight,
    required this.pictureWidth,
    required this.onShift,
    required this.onPreview,
    required this.onClose,
  });

  final ChannelActions actions;
  final List<MenuEntry> menu;
  final LibraryChannel? current;

  /// The past programme being watched on [current].
  final Programme? replay;
  final DateTime now;

  /// Room taken by the picture, at the top left of the page.
  final double headerHeight;
  final double pictureWidth;

  /// How far the page is pushed: the picture has to follow.
  final ValueChanged<double> onShift;

  /// Plays without leaving the guide.
  final ValueChanged<LibraryChannel> onPreview;
  final VoidCallback onClose;

  @override
  State<GuideLayer> createState() => _GuideLayerState();
}

class _GuideLayerState extends State<GuideLayer> {
  final _keys = FocusNode(debugLabel: 'guide');
  final _ok = Press();
  final _left = Press();
  late final ScrollController _rows;
  late DateTime _origin;
  GuideZone _zone = GuideZone.grid;

  /// The selection is a moment on a row: it survives a change of row.
  late DateTime _moment = widget.now;
  int _row = 0;
  double _windowMinutes = 180;

  Library get library => widget.actions.library;
  double get _rowHeight => library.settings[Setting.rowHeight].toDouble();
  LibraryChannel? get _item => library.visible.elementAtOrNull(_row);

  @override
  void initState() {
    super.initState();
    // The stage holds the focus: autofocus alone would not take it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
    _row = _currentRow;
    _origin = _halfHour(widget.now);
    _rows = ScrollController(
      initialScrollOffset: (_row - 3).clamp(0, 1 << 30) * _rowHeight,
    );
  }

  @override
  void didUpdateWidget(GuideLayer old) {
    super.didUpdateWidget(old);
    // Time goes on while the guide stays open.
    if (_moment == old.now) _goTo(widget.now, quiet: true);
    if (_row >= library.visible.length) _row = 0;
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    super.dispose();
  }

  int get _currentRow {
    final found =
        library.visible.indexWhere((c) => c.key == widget.current?.key);
    return found < 0 ? 0 : found;
  }

  DateTime _halfHour(DateTime time) => time.subtract(Duration(
        minutes: time.minute % 30,
        seconds: time.second,
        milliseconds: time.millisecond,
        microseconds: time.microsecond,
      ));

  Programme? get _programme => library.guide
      .between(_item, _moment, _moment.add(const Duration(seconds: 1)))
      .firstOrNull;

  bool get _isPresent =>
      _programme?.isOnAirAt(widget.now) ?? !_moment.isAfter(widget.now);

  void _goToRow(int row) {
    if (library.visible.isEmpty) return;
    setState(() => _row = row);
    if (!_rows.hasClients) return;
    final view = _rows.position.viewportDimension;
    _rows.slideTo((_row + 0.5) * _rowHeight - view / 2);
  }

  void _moveRow(int step, bool held) =>
      _goToRow(around(_row, step, library.visible.length, held: held));

  void _moveTime(int step) {
    final programme = _programme;
    _goTo(step > 0
        ? programme?.stop ?? _moment.add(const Duration(minutes: 30))
        : (programme?.start ?? _moment.subtract(const Duration(minutes: 29)))
            .subtract(const Duration(minutes: 1)));
  }

  void _goTo(DateTime moment, {bool quiet = false}) {
    final first = widget.now.subtract(const Duration(days: guideDaysBack));
    final last = widget.now.add(const Duration(days: guideDaysAhead));
    if (moment.isBefore(first) || moment.isAfter(last)) return;
    void move() {
      _moment = moment;
      final programme = _programme;
      final start = programme?.start ?? moment;
      final end = _origin.add(Duration(minutes: _windowMinutes.round() - 45));
      if (programme?.isOnAirAt(widget.now) ?? moment == widget.now) {
        _origin = _halfHour(widget.now);
      } else if (moment.isBefore(_origin) || start.isAfter(end)) {
        _origin = _halfHour(start.subtract(const Duration(minutes: 15)));
      }
    }

    quiet ? move() : setState(move);
  }

  void _moveGroup(int step, bool held) {
    library.showBeside(step, held: held);
    _entered();
  }

  /// Another group is open: start from the channel being watched, or the top.
  void _entered() {
    setState(() {
      _row = _currentRow;
      _moment = widget.now;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goToRow(_row);
    });
  }

  void _activate() {
    final item = _item;
    if (item == null) return;
    final programme = _programme;
    final here = item.key == widget.current?.key;
    if (_isPresent) {
      // During a replay, the present is another picture.
      final watched = here && widget.replay == null;
      library.settings.on(Setting.preview) && !watched
          ? widget.onPreview(item)
          : watched
              ? widget.onClose()
              : widget.actions.play(item);
    } else if (here && (programme?.isSame(widget.replay) ?? false)) {
      widget.onClose();
    } else if (programme != null) {
      widget.actions.openProgramme(context, item, programme, widget.now);
    }
  }

  void _showOptions() {
    if (_item case final item?) {
      widget.actions.showChannel(context, item, _programme);
    }
  }

  void _showGroupOptions() => showOptions(
        context,
        title: openShelfName(library),
        subtitle: '${library.sizeOf(library.shelf)} chaînes',
        changes: library,
        options: () => groupOptions(context, library),
      );

  void _select(int row, Programme? programme) => setState(() {
        _zone = GuideZone.grid;
        _row = row;
        _moment = programme == null || programme.isOnAirAt(widget.now)
            ? widget.now
            : programme.start.isBefore(_origin)
                ? _origin
                : programme.start;
      });

  void _tap(int row, Programme? programme) {
    final same = _zone == GuideZone.grid &&
        row == _row &&
        (programme == null || identical(programme, _programme));
    same ? _activate() : _select(row, programme);
  }

  void _toZone(GuideZone zone) {
    // The menu takes the keys by itself.
    if (zone != GuideZone.menu) _keys.requestFocus();
    setState(() => _zone = zone);
    widget.onShift(switch (zone) {
      GuideZone.grid => 0,
      GuideZone.groups => GroupsColumn.width,
      GuideZone.menu =>
        GroupsColumn.width + MainMenu.wideWidth - MainMenu.narrowWidth,
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_zone == GuideZone.menu) return KeyEventResult.ignored;
    final groups = _zone == GuideZone.groups;
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _ok.handle(
        event,
        short: groups ? () => _toZone(GuideZone.grid) : _activate,
        long: groups ? _showGroupOptions : _showOptions,
      );
    }
    // From the present, a press goes to the groups and a hold to the past.
    if (key == LogicalKeyboardKey.arrowLeft &&
        !groups &&
        (_isPresent || event is! KeyDownEvent)) {
      return _left.handle(
        event,
        short: () => _toZone(GuideZone.groups),
        long: () => _moveTime(-1),
        repeats: true,
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (Press.isBack(key)) {
      if (event is KeyDownEvent) {
        _toZone(groups ? GuideZone.menu : GuideZone.groups);
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.contextMenu) {
      groups ? _showGroupOptions() : _showOptions();
      return KeyEventResult.handled;
    }
    final held = event is KeyRepeatEvent;
    return groups ? _onGroupKey(key, held) : _onGridKey(key, held);
  }

  KeyEventResult _onGroupKey(LogicalKeyboardKey key, bool held) {
    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _moveGroup(-1, held);
      case LogicalKeyboardKey.arrowDown:
        _moveGroup(1, held);
      case LogicalKeyboardKey.pageUp:
        _moveGroup(-8, held);
      case LogicalKeyboardKey.pageDown:
        _moveGroup(8, held);
      case LogicalKeyboardKey.arrowRight:
        _toZone(GuideZone.grid);
      case LogicalKeyboardKey.arrowLeft:
        _toZone(GuideZone.menu);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onGridKey(LogicalKeyboardKey key, bool held) {
    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _moveRow(-1, held);
      case LogicalKeyboardKey.arrowDown:
        _moveRow(1, held);
      case LogicalKeyboardKey.pageUp || LogicalKeyboardKey.channelUp:
        _moveRow(-7, held);
      case LogicalKeyboardKey.pageDown || LogicalKeyboardKey.channelDown:
        _moveRow(7, held);
      case LogicalKeyboardKey.arrowLeft:
        _moveTime(-1);
      case LogicalKeyboardKey.arrowRight:
        _moveTime(1);
      case LogicalKeyboardKey.home:
        _goTo(widget.now);
      case LogicalKeyboardKey.keyF:
        if (_item case final item?) library.toggleFavourite(item);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: Material(
          color: Tone.ground,
          child: Row(
            children: [
              MainMenu(
                entries: widget.menu,
                open: _zone == GuideZone.menu,
                onInside: () => _toZone(GuideZone.groups),
                onClose: widget.onClose,
              ),
              _groups(),
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: widget.headerHeight,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          widget.pictureWidth + guidePictureGap * 2,
                          18,
                          24,
                          8,
                        ),
                        child: _details(),
                      ),
                    ),
                    Expanded(child: LayoutBuilder(builder: _grid)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _details() => GuideDetails(
        watched: _item?.key == widget.current?.key &&
            (_programme?.isSame(widget.replay) ?? false),
        item: _item,
        programme: _programme,
        now: widget.now,
        loading: library.guideStatus == GuideStatus.loading,
        favourite: _item != null && library.isFavourite(_item!),
        group: openShelfName(library),
        narrow: _zone != GuideZone.grid,
        onGroups: () => _toZone(
          _zone == GuideZone.grid ? GuideZone.groups : GuideZone.grid,
        ),
      );

  Widget _groups() => AnimatedContainer(
        duration: slideTime,
        curve: slideCurve,
        width: _zone == GuideZone.grid ? 0 : GroupsColumn.width,
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.centerRight,
            minWidth: GroupsColumn.width,
            maxWidth: GroupsColumn.width,
            child: GroupsColumn(
              entries: groupEntries(library),
              selected: library.shelves.indexOf(library.shelf),
              lit: _zone == GuideZone.groups,
              onSelect: (index) {
                library.show(library.shelves[index]);
                _entered();
                _toZone(GuideZone.grid);
              },
              onOptions: (index) {
                library.show(library.shelves[index]);
                _showGroupOptions();
              },
            ),
          ),
        ),
      );

  Widget _grid(BuildContext context, BoxConstraints size) {
    _windowMinutes = (size.maxWidth - guideChannelWidth).clamp(210, 1 << 20) /
        pixelsPerMinute;
    final origin = _origin.millisecondsSinceEpoch / 60000;
    final agenda = widget.actions.agenda;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: origin),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (context, minutes, _) {
        final left = DateTime.fromMillisecondsSinceEpoch(
          (minutes * 60000).round(),
          isUtc: true,
        );
        final right = left.add(Duration(minutes: _windowMinutes.ceil()));
        return Column(
          children: [
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  SizedBox(width: guideChannelWidth, child: _day()),
                  Expanded(child: GuideHours(origin: left, now: widget.now)),
                ],
              ),
            ),
            Expanded(
              child: library.visible.isEmpty
                  ? _empty()
                  : ListView.builder(
                      controller: _rows,
                      itemExtent: _rowHeight,
                      itemCount: library.visible.length,
                      itemBuilder: (_, index) {
                        final item = library.visible[index];
                        final chosen =
                            index == _row && _zone == GuideZone.grid;
                        return GuideRow(
                          agenda: agenda,
                          item: item,
                          programmes: library.programmesBetween(item, left, right),
                          origin: left,
                          now: widget.now,
                          number: library.showsNumbers
                              ? '${library.numberOf(item) ?? ''}'
                              : null,
                          favourite: library.isFavourite(item),
                          playing: item.key == widget.current?.key,
                          watched: item.key == widget.current?.key
                              ? widget.replay
                              : null,
                          rowSelected: chosen,
                          selected: chosen ? _programme : null,
                          onTap: (programme) => _tap(index, programme),
                          onOptions: (programme) {
                            _select(index, programme);
                            _showOptions();
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _empty() => Center(
        child: Text(
          library.loading
              ? 'Les chaînes se chargent…'
              : library.shelf.isFavourites
                  ? 'Aucun favori. OK long sur une chaîne pour en ajouter.'
                  : 'Aucune chaîne ici.',
          style: const TextStyle(fontSize: 18, color: Tone.soft),
        ),
      );

  /// The day shown. The arrows go to another one, a click on it to now.
  Widget _day() {
    final day = dayName(_moment, widget.now);
    Widget arrow(IconData icon, String label, int days) => IconButton(
          tooltip: label,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 34, height: 34),
          color: Tone.soft,
          onPressed: () => _goTo(_moment.add(Duration(days: days))),
          icon: Icon(icon, size: 22),
        );
    return ExcludeFocus(
      child: Row(
        children: [
          const SizedBox(width: 6),
          arrow(Icons.chevron_left_rounded, 'Jour précédent', -1),
          Expanded(
            child: InkWell(
              onTap: () => _goTo(widget.now),
              child: Text(
                day == 'Aujourd’hui' ? '$day, ${clock(widget.now)}' : day,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 16, color: Tone.accent),
              ),
            ),
          ),
          arrow(Icons.chevron_right_rounded, 'Jour suivant', 1),
          const SizedBox(width: 10),
        ],
      ),
    );
  }
}
