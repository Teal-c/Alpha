import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../playback/playback.dart';
import '../options/channel_options.dart';
import '../options/title_options.dart';
import '../press.dart';
import '../alpha_theme.dart';
import '../widgets/channel_logo.dart';
import '../widgets/main_menu.dart';
import '../widgets/slide_to.dart';
import '../widgets/tile_row.dart';
import 'guide_grid.dart' show guidePictureGap;
import 'home_header.dart';
import 'home_rows.dart';
import 'home_tile.dart';

/// The first page: the channel being watched at the top, with its picture,
/// and lines of tiles under it.
class HomeLayer extends StatefulWidget {
  const HomeLayer({
    super.key,
    required this.actions,
    required this.catalogue,
    required this.playback,
    required this.menu,
    required this.place,
    required this.now,
    required this.headerHeight,
    required this.picture,
    required this.onShift,
    required this.onPicture,
    required this.onPlay,
    required this.onTitle,
    required this.onChannels,
    required this.onClose,
  });

  final ChannelActions actions;
  final Catalogue catalogue;
  final Playback playback;
  final List<MenuEntry> menu;
  final HomePlace place;
  final DateTime now;

  /// Room taken by the picture, drawn over the page by the stage.
  final double headerHeight;
  final Size picture;

  /// How far the menu pushes the page: the picture has to follow.
  final ValueChanged<double> onShift;

  /// OK on the picture.
  final VoidCallback onPicture;
  final ValueChanged<LibraryChannel> onPlay;
  final ValueChanged<VideoTitle> onTitle;

  /// To the page of the channels.
  final VoidCallback onChannels;

  /// Back from the menu.
  final VoidCallback onClose;

  @override
  State<HomeLayer> createState() => _HomeLayerState();
}

class _HomeLayerState extends State<HomeLayer> {
  final _keys = FocusNode(debugLabel: 'home');
  final _ok = Press();
  final _lines = ScrollController();
  bool _menu = false;
  List<HomeRow> _rows = const [];
  Set<String> _asked = const {};

  Library get library => widget.actions.library;
  Playback get playback => widget.playback;
  HomePlace get place => widget.place;

  /// What the picture shows, or would show with OK.
  LibraryChannel? get _item => playback.feature != null
      ? null
      : playback.current ?? library.lastChannel;

  Programme? _onAir(LibraryChannel item) =>
      library.onAir(item, widget.now);

  bool get _hasPicture => playback.feature != null || _item != null;

  /// The chosen line, or null on the picture.
  HomeRow? get _row {
    final row = _rows
        .where((r) => r.kind == place.row && (r.count ?? 0) > 0)
        .firstOrNull;
    // Nothing above: the first line there is.
    return row ?? (_hasPicture ? null : _rows.firstOrNull);
  }

  int _tileOf(HomeRow row) =>
      (place.tiles[row.kind] ?? 0).clamp(0, (row.count ?? 1) - 1);

  @override
  void initState() {
    super.initState();
    _find();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _keys.requestFocus();
      _ask();
      if (_row case final row? when _lines.hasClients) {
        final view = _lines.position.viewportDimension;
        _lines.jumpTo(
          _offsetOf(row, view).clamp(0, _lines.position.maxScrollExtent),
        );
      }
    });
  }

  @override
  void didUpdateWidget(HomeLayer old) {
    super.didUpdateWidget(old);
    _find();
    if (setEquals(_asked, _sources)) return;
    // Sources came or went while the page is open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _ask();
    });
  }

  @override
  void dispose() {
    _keys.dispose();
    _lines.dispose();
    super.dispose();
  }

  Set<String> get _sources => {for (final s in library.sources) s.id};

  void _ask() {
    _asked = _sources;
    final catalogue = widget.catalogue;
    unawaited(
      catalogue.openNewest().then((_) => catalogue.prepareSheets()),
    );
  }

  void _find() =>
      _rows = homeRows(library, widget.catalogue, above: _item?.key);

  double _topOf(HomeRow row) => _rows
      .takeWhile((r) => r.kind != row.kind)
      .fold(0.0, (top, r) => top + TileRow.heightOf(r.height));

  /// The least to go down to see all of [row]. Always the top of a line:
  /// never a piece of one above.
  double _offsetOf(HomeRow row, double view) {
    final top = _topOf(row);
    final bottom = top + TileRow.heightOf(row.height);
    return _rows.map(_topOf).firstWhere(
          (start) => bottom - start <= view,
          orElse: () => top,
        );
  }

  void _openMenu(bool open) {
    // The menu takes the keys by itself.
    if (!open) _keys.requestFocus();
    setState(() => _menu = open);
    widget.onShift(open ? MainMenu.wideWidth - MainMenu.narrowWidth : 0);
  }

  void _toRow(HomeRow? row) {
    setState(() => place.row = row?.kind);
    _glance();
    if (!_lines.hasClients) return;
    final view = _lines.position.viewportDimension;
    _lines.slideTo(row == null ? 0 : _offsetOf(row, view), milliseconds: 180);
  }

  /// The picture and the lines make a list, whose ends meet.
  void _moveRow(int step, bool held) {
    final stops = <HomeRow?>[
      if (_hasPicture) null,
      ..._rows.where((r) => (r.count ?? 0) > 0),
    ];
    final from = stops.indexWhere((r) => r?.kind == _row?.kind);
    if (from >= 0) _toRow(stops[around(from, step, stops.length, held: held)]);
  }

  void _moveTile(HomeRow row, int step, bool held) {
    setState(
      () => place.tiles[row.kind] =
          around(_tileOf(row), step, row.count!, held: held),
    );
    _glance();
  }

  /// Its page is made ready while the person is on it.
  void _glance() => widget.catalogue.glance(switch (_row) {
        final TitlesRow row => row.titles?.elementAtOrNull(_tileOf(row)),
        _ => null,
      });

  void _open(HomeRow row, int index) {
    place
      ..row = row.kind
      ..tiles[row.kind] = index;
    switch (row) {
      case ChannelsRow(:final items):
        widget.onPlay(items[index]);
      case TitlesRow(:final titles):
        widget.onTitle(titles![index]);
      case NoFavouriteRow():
        widget.onChannels();
    }
  }

  void _showOptions(HomeRow? row, int index) {
    switch (row) {
      case null:
        if (_item case final item?) _showChannel(item);
      case ChannelsRow(:final items):
        _showChannel(items[index]);
      case TitlesRow(:final titles):
        final title = titles![index];
        unawaited(showTitleOptions(
          context,
          widget.catalogue,
          title,
          onOpen: () => _open(row, index),
        ));
      case NoFavouriteRow():
    }
  }

  void _showChannel(LibraryChannel item) =>
      unawaited(widget.actions.showChannel(context, item, _onAir(item)));

  void _mark(HomeRow? row, int index) {
    switch (row) {
      case null:
        if (_item case final item?) library.toggleFavourite(item);
      case ChannelsRow(:final items):
        library.toggleFavourite(items[index]);
      case TitlesRow(:final titles):
        widget.catalogue.toggleList(titles![index]);
      case NoFavouriteRow():
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_menu) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final row = _row;
    final index = row == null ? 0 : _tileOf(row);
    if (Press.isOk(key)) {
      return _ok.handle(
        event,
        short: () => row == null ? widget.onPicture() : _open(row, index),
        long: () => _showOptions(row, index),
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final held = event is KeyRepeatEvent;
    if (Press.isBack(key)) {
      if (!held) row == null || !_hasPicture ? _openMenu(true) : _toRow(null);
      return KeyEventResult.handled;
    }
    switch (key) {
      case LogicalKeyboardKey.arrowUp:
        _moveRow(-1, held);
      case LogicalKeyboardKey.arrowDown:
        _moveRow(1, held);
      case LogicalKeyboardKey.arrowLeft when row != null && index > 0:
        _moveTile(row, -1, held);
      case LogicalKeyboardKey.arrowLeft:
        if (!held) _openMenu(true);
      case LogicalKeyboardKey.arrowRight:
        if (row != null) _moveTile(row, 1, held);
      case LogicalKeyboardKey.keyM || LogicalKeyboardKey.contextMenu:
        _showOptions(row, index);
      case LogicalKeyboardKey.keyF:
        _mark(row, index);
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
                open: _menu,
                onInside: () => _openMenu(false),
                // Nothing to go back to: into the page.
                onClose: () => playback.status == PlaybackStatus.idle
                    ? _openMenu(false)
                    : widget.onClose(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_hasPicture) _header(),
                    Expanded(child: LayoutBuilder(builder: _list)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  /// Room at the end for the last line to stop where [_offsetOf] says.
  Widget _list(BuildContext context, BoxConstraints size) {
    var room = 0.0;
    if (_rows.lastOrNull case final last?) {
      final end = _topOf(last) + TileRow.heightOf(last.height);
      room = max(0, _offsetOf(last, size.maxHeight) + size.maxHeight - end);
    }
    return SingleChildScrollView(
      controller: _lines,
      padding: EdgeInsets.only(bottom: room),
      child: Column(children: [for (final row in _rows) _line(row)]),
    );
  }

  Widget _header() {
    final item = _item;
    return SizedBox(
      height: widget.headerHeight,
      child: Stack(
        children: [
          // The edge of the choice, around the picture.
          Positioned(
            top: guidePictureGap - 4,
            left: guidePictureGap - 4,
            width: widget.picture.width + 8,
            height: widget.picture.height + 8,
            child: Semantics(
              button: true,
              label: 'Plein cadre',
              onTap: widget.onPicture,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _row == null && !_menu ? Tone.lit : Tone.panel,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ),
          // Nothing plays: the channel that OK would open.
          if (item != null && playback.status == PlaybackStatus.idle)
            Positioned(
              top: guidePictureGap,
              left: guidePictureGap,
              width: widget.picture.width,
              height: widget.picture.height,
              child: _offer(item),
            ),
          Positioned.fill(
            left: widget.picture.width + guidePictureGap * 2.4,
            top: guidePictureGap,
            right: 24,
            child: HomeHeader(
              item: item,
              programme: playback.replay ?? (item == null ? null : _onAir(item)),
              playback: playback,
              now: widget.now,
              favourite: item != null && library.isFavourite(item),
              narrow: _menu,
            ),
          ),
        ],
      ),
    );
  }

  Widget _offer(LibraryChannel item) => InkWell(
        canRequestFocus: false,
        onTap: widget.onPicture,
        child: ColoredBox(
          color: Tone.raised,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ChannelBadge(item, size: widget.picture.height * 0.3),
              const SizedBox(height: 10),
              const Icon(
                Icons.play_circle_outline_rounded,
                size: 36,
                color: Tone.text,
              ),
            ],
          ),
        ),
      );

  Widget _line(HomeRow row) {
    final here = !_menu && row.kind == _row?.kind;
    return TileRow(
      key: ValueKey(row.kind),
      title: row.title,
      count: row.count,
      selected: _tileOf(row),
      lit: here,
      width: row.width,
      height: row.height,
      tile: (context, index) => HomeTile(
        row,
        index,
        library: library,
        catalogue: widget.catalogue,
        current: playback.current,
        now: widget.now,
        lit: here && index == _tileOf(row),
        onTap: () => _open(row, index),
        onOptions: () => _showOptions(row, index),
      ),
    );
  }
}
