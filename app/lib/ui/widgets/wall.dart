import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../press.dart';
import '../alpha_theme.dart';
import 'groups_column.dart';
import 'main_menu.dart';
import 'slide_to.dart';

typedef WallTile = Widget Function(
  int index, {
  required double width,
  required bool lit,
  required VoidCallback onTap,
});

/// A page of the main menu made of tiles: the groups on the left, the tiles of
/// the open one beside them.
class Wall extends StatefulWidget {
  const Wall({
    super.key,
    required this.menu,
    this.title = '',
    this.detail = '',
    this.header,
    required this.empty,
    required this.place,
    this.first,
    required this.groups,
    required this.group,
    required this.onGroup,
    required this.count,
    required this.wanted,
    required this.heightOf,
    required this.tile,
    required this.onOpen,
    required this.onOptions,
    required this.onMark,
    required this.onClose,
    this.onSelected,
    this.onShift,
  });

  /// On both sides of the tiles.
  static const margin = 36.0;

  final List<MenuEntry> menu;
  final String title;
  final String detail;

  /// In the place of the title.
  final Widget? header;

  /// Said when there is no tile.
  final String empty;

  /// What is shown: each has its own place, kept while Alpha runs.
  final Object place;

  /// The tile to open on, instead of the place it was left at.
  final int? first;

  /// Null for a page without groups.
  final List<GroupEntry>? groups;
  final int group;
  final ValueChanged<int> onGroup;

  final int count;

  /// The width of a tile, and its height once the row is filled.
  final double wanted;
  final double Function(double width) heightOf;
  final WallTile tile;

  final ValueChanged<int> onOpen;

  /// Of a tile, or of the open group.
  final ValueChanged<int?> onOptions;

  /// F: a favourite, or the list of the person.
  final ValueChanged<int> onMark;
  final VoidCallback onClose;

  /// Told of the tile the person is on, then with [chosen], or of the one
  /// that waits while they are in the groups or the menu.
  final void Function(int index, {required bool chosen})? onSelected;

  /// How far the menu pushes the page.
  final ValueChanged<double>? onShift;

  @override
  State<Wall> createState() => _WallState();
}

enum _Zone { menu, groups, tiles }

class _WallState extends State<Wall> {
  static const _gap = 22.0;

  final _keys = FocusNode(debugLabel: 'wall');
  final _ok = Press();
  late final ScrollController _rows;
  _Zone _zone = _Zone.tiles;
  int _index = 0;
  int _columns = 1;
  double _rowHeight = 300;

  static final _places = <Object, (int, double)>{};

  void _toZone(_Zone zone) {
    // The menu takes the keys by itself.
    if (zone != _Zone.menu) _keys.requestFocus();
    setState(() => _zone = zone);
    widget.onShift?.call(
      zone == _Zone.menu ? MainMenu.wideWidth - MainMenu.narrowWidth : 0,
    );
    _tell(chosen: zone == _Zone.tiles);
  }

  void _tell({bool chosen = true}) =>
      widget.onSelected?.call(_index, chosen: chosen);

  /// Under the mouse, once it moves: nothing scrolls then.
  void _point(int index) {
    if (_zone == _Zone.menu || _zone == _Zone.tiles && index == _index) return;
    setState(() {
      _zone = _Zone.tiles;
      _index = index;
    });
    _tell();
  }

  void _left() => _toZone(
        _zone == _Zone.tiles && widget.groups != null
            ? _Zone.groups
            : _Zone.menu,
      );

  @override
  void initState() {
    super.initState();
    final (index, offset) = _places[widget.place] ?? (0, 0.0);
    _index = widget.first ?? index;
    _rows = ScrollController(
      initialScrollOffset: widget.first == null ? offset : 0,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _keys.requestFocus();
      widget.first != null ? _select(_index) : _tell();
    });
  }

  @override
  void didUpdateWidget(Wall old) {
    super.didUpdateWidget(old);
    if (_index >= widget.count) {
      _index = widget.count == 0 ? 0 : widget.count - 1;
    }
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    super.dispose();
  }

  void _open(int index) {
    _places[widget.place] = (index, _rows.hasClients ? _rows.offset : 0);
    widget.onOpen(index);
  }

  void _select(int index) {
    if (widget.count == 0) return;
    setState(() => _index = index.clamp(0, widget.count - 1));
    _tell();
    if (!_rows.hasClients) return;
    final row = _index ~/ _columns;
    final view = _rows.position.viewportDimension;
    _rows.slideTo((row + 0.5) * _rowHeight - view / 2, milliseconds: 160);
  }

  /// In the same column, or on the last tile of a shorter row.
  void _moveRow(int step, bool held) {
    final rows = (widget.count / _columns).ceil();
    if (rows == 0) return;
    final row = around(_index ~/ _columns, step, rows, held: held);
    _select(row * _columns + _index % _columns);
  }

  void _show(int group) {
    widget.onGroup(group);
    setState(() => _index = 0);
    if (_rows.hasClients) _rows.jumpTo(0);
    _tell(chosen: false);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_zone == _Zone.menu) return KeyEventResult.ignored;
    final groups = _zone == _Zone.groups;
    final tile = groups || _index >= widget.count ? null : _index;
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _ok.handle(
        event,
        short: () {
          if (groups) _toZone(_Zone.tiles);
          if (tile != null) _open(tile);
        },
        long: () => widget.onOptions(tile),
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (Press.isBack(key)) {
      if (event is KeyDownEvent) _left();
    } else if (key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.contextMenu) {
      widget.onOptions(tile);
    } else if (groups) {
      return _onGroupKey(key, event is KeyRepeatEvent);
    } else {
      return _onTileKey(key, event is KeyRepeatEvent);
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onGroupKey(LogicalKeyboardKey key, bool held) {
    final step = switch (key) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.pageUp => -8,
      LogicalKeyboardKey.pageDown => 8,
      _ => 0,
    };
    if (step != 0) {
      _show(around(widget.group, step, widget.groups!.length, held: held));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _toZone(_Zone.tiles);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _left();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _onTileKey(LogicalKeyboardKey key, bool held) {
    switch (key) {
      case LogicalKeyboardKey.arrowLeft when _index % _columns == 0:
        _left();
      case LogicalKeyboardKey.arrowLeft:
        _select(_index - 1);
      case LogicalKeyboardKey.arrowRight:
        _select(_index + 1);
      case LogicalKeyboardKey.arrowUp:
        _moveRow(-1, held);
      case LogicalKeyboardKey.arrowDown:
        _moveRow(1, held);
      case LogicalKeyboardKey.pageUp:
        _moveRow(-3, held);
      case LogicalKeyboardKey.pageDown:
        _moveRow(3, held);
      case LogicalKeyboardKey.keyF:
        if (_index < widget.count) widget.onMark(_index);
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
                open: _zone == _Zone.menu,
                onInside: () => _toZone(
                  widget.groups == null ? _Zone.tiles : _Zone.groups,
                ),
                onClose: widget.onClose,
              ),
              if (widget.groups case final groups?)
                SizedBox(
                  width: GroupsColumn.width,
                  child: GroupsColumn(
                    entries: groups,
                    selected: widget.group,
                    lit: _zone == _Zone.groups,
                    onSelect: _show,
                    onOptions: (index) {
                      _show(index);
                      widget.onOptions(null);
                    },
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    widget.header ?? _header(),
                    Expanded(child: LayoutBuilder(builder: _tiles)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(Wall.margin, 28, Wall.margin, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              widget.title,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                widget.detail,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, color: Tone.soft),
              ),
            ),
          ],
        ),
      );

  Widget _tiles(BuildContext context, BoxConstraints size) {
    if (widget.count == 0) {
      return Center(
        child: Text(
          widget.empty,
          style: const TextStyle(fontSize: 18, color: Tone.soft),
        ),
      );
    }
    final room = size.maxWidth - Wall.margin * 2;
    _columns =
        ((room + _gap) / (widget.wanted + _gap)).floor().clamp(2, 12);
    final width = (room - _gap * (_columns - 1)) / _columns;
    final height = widget.heightOf(width);
    _rowHeight = height + _gap;
    return GridView.builder(
      controller: _rows,
      padding: const EdgeInsets.fromLTRB(Wall.margin, 10, Wall.margin, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _columns,
        crossAxisSpacing: _gap,
        mainAxisSpacing: _gap,
        mainAxisExtent: height,
      ),
      itemCount: widget.count,
      itemBuilder: (_, index) {
        final tile = widget.tile(
          index,
          width: width,
          lit: index == _index && _zone == _Zone.tiles,
          onTap: () {
            _index = index;
            _open(index);
          },
        );
        return widget.onSelected == null
            ? tile
            : MouseRegion(onHover: (_) => _point(index), child: tile);
      },
    );
  }
}
