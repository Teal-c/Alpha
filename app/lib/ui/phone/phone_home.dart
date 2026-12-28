import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../../playback/playback.dart';
import '../layers/home_rows.dart';
import '../layers/home_tile.dart';
import '../options/channel_options.dart';
import '../options/title_options.dart';
import '../widgets/tile_row.dart';
import 'phone_now.dart';

/// What is being watched, then the same lines as on a television.
class PhoneHome extends StatefulWidget {
  const PhoneHome({
    super.key,
    required this.actions,
    required this.catalogue,
    required this.playback,
    required this.now,
    required this.onPlay,
    required this.onTitle,
    required this.onChannels,
    required this.onPicture,
  });

  final ChannelActions actions;
  final Catalogue catalogue;
  final Playback playback;
  final DateTime now;
  final ValueChanged<LibraryChannel> onPlay;
  final ValueChanged<VideoTitle> onTitle;
  final VoidCallback onChannels;

  /// To the page of what is on the picture.
  final VoidCallback onPicture;

  @override
  State<PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends State<PhoneHome> {
  Set<String> _asked = const {};

  Library get library => widget.actions.library;
  Playback get playback => widget.playback;
  Set<String> get _sources => {for (final s in library.sources) s.id};

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(PhoneHome old) {
    super.didUpdateWidget(old);
    if (!setEquals(_asked, _sources)) _ask();
  }

  /// It says at once that it loads: not while the page is being built.
  void _ask() {
    _asked = _sources;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final catalogue = widget.catalogue;
      unawaited(
        catalogue.openNewest().then((_) => catalogue.prepareSheets()),
      );
    });
  }

  void _open(HomeRow row, int index) => switch (row) {
        ChannelsRow(:final items) => widget.onPlay(items[index]),
        TitlesRow(:final titles) => widget.onTitle(titles![index]),
        NoFavouriteRow() => widget.onChannels(),
      };

  void _showOptions(HomeRow row, int index) {
    switch (row) {
      case ChannelsRow(:final items):
        final item = items[index];
        unawaited(widget.actions.showChannel(
          context,
          item,
          library.onAir(item, widget.now),
        ));
      case TitlesRow(:final titles):
        unawaited(showTitleOptions(
          context,
          widget.catalogue,
          titles![index],
          onOpen: () => _open(row, index),
        ));
      case NoFavouriteRow():
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = playback.feature != null
        ? null
        : playback.current ?? library.lastChannel;
    final rows = homeRows(library, widget.catalogue, above: item?.key);
    return Column(
      children: [
        PhoneNow(
          actions: widget.actions,
          playback: playback,
          item: item,
          now: widget.now,
          onTap: playback.feature != null || playback.current != null
              ? widget.onPicture
              : item == null
                  ? null
                  : () => widget.onPlay(item),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey('home'),
            padding: const EdgeInsets.only(bottom: 12),
            children: [for (final row in rows) _line(row)],
          ),
        ),
      ],
    );
  }

  Widget _line(HomeRow row) => TileRow(
        key: ValueKey(row.kind),
        title: row.title,
        count: row.count,
        selected: 0,
        lit: false,
        width: row.width,
        height: row.height,
        tile: (_, index) => HomeTile(
          row,
          index,
          library: library,
          catalogue: widget.catalogue,
          current: playback.current,
          now: widget.now,
          lit: false,
          onTap: () => _open(row, index),
          onOptions: () => _showOptions(row, index),
        ),
      );
}
