import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../messages.dart';
import '../options/channel_options.dart';
import '../options/group_options.dart';
import '../options/options_panel.dart';
import '../widgets/channel_tile.dart';
import '../widgets/groups_column.dart';
import '../widgets/main_menu.dart';
import '../widgets/wall.dart';
import 'guide_grid.dart';
import 'tv_header.dart';

/// TV: the groups on the left, the channels of the open one beside them, and
/// the chosen one on the picture above. When each programme is on is for the
/// guide.
class ChannelWall extends StatefulWidget {
  const ChannelWall({
    super.key,
    required this.actions,
    required this.menu,
    required this.current,
    required this.idle,
    required this.picture,
    required this.now,
    required this.onShift,
    required this.onPreview,
    required this.onPlay,
    required this.onClose,
  });

  /// Where the picture is, from the left of the page.
  static const pictureLeft =
      MainMenu.narrowWidth + GroupsColumn.width + Wall.margin;

  final ChannelActions actions;
  final List<MenuEntry> menu;
  final LibraryChannel? current;

  /// True while nothing is on the picture.
  final bool idle;
  final Size picture;
  final DateTime now;

  /// The menu pushes the page, and the picture with it.
  final ValueChanged<double> onShift;

  /// The person stays on a channel.
  final ValueChanged<LibraryChannel> onPreview;
  final ValueChanged<LibraryChannel> onPlay;
  final VoidCallback onClose;

  @override
  State<ChannelWall> createState() => _ChannelWallState();
}

class _ChannelWallState extends State<ChannelWall> {
  /// Going through the channels opens none: many servers refuse for a while
  /// after each change.
  static const _stay = Duration(seconds: 3);

  late int _index = _here < 0 ? 0 : _here;
  Timer? _timer;
  bool _opened = false;
  bool _narrow = false;

  Library get library => widget.actions.library;
  int get _here =>
      library.visible.indexWhere((c) => c.key == widget.current?.key);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onSelected(int index, {required bool chosen}) {
    // What plays goes on when the page opens, even from another group.
    final quiet = !_opened && !widget.idle;
    _opened = true;
    _timer?.cancel();
    setState(() => _index = index);
    if (!chosen || quiet) return;
    _timer = Timer(_stay, () {
      final item = library.visible.elementAtOrNull(_index);
      if (item == null || !widget.idle && item.key == widget.current?.key) {
        return;
      }
      widget.onPreview(item);
    });
  }

  void _onShift(double shift) {
    setState(() => _narrow = shift > 0);
    widget.onShift(shift);
  }

  @override
  Widget build(BuildContext context) {
    final items = library.visible;
    final chosen = items.elementAtOrNull(_index);
    return Wall(
      menu: widget.menu,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(
          Wall.margin,
          guidePictureGap,
          Wall.margin,
          10,
        ),
        child: SizedBox(
          height: widget.picture.height,
          child: TvHeader(
            picture: widget.picture,
            idle: widget.idle,
            item: chosen,
            programme:
                chosen == null ? null : library.onAir(chosen, widget.now),
            now: widget.now,
            favourite: chosen != null && library.isFavourite(chosen),
            shelf: '${openShelfName(library)}, ${items.length} '
                'chaîne${items.length > 1 ? 's' : ''}',
            narrow: _narrow,
          ),
        ),
      ),
      empty: library.loading
          ? 'Les chaînes se chargent…'
          : library.shelf.isFavourites
              ? 'Aucun favori. OK long sur une chaîne pour en ajouter.'
              : 'Aucune chaîne ici.',
      place: library.shelf,
      first: _here < 0 ? null : _here,
      groups: groupEntries(library),
      group: library.shelves.indexOf(library.shelf),
      onGroup: (index) => library.show(library.shelves[index]),
      count: items.length,
      wanted: 176,
      heightOf: ChannelTile.heightOf,
      tile: (index, {required width, required lit, required onTap}) {
        final item = items[index];
        return ChannelTile(
          item,
          programme: library.onAir(item, widget.now),
          now: widget.now,
          lit: lit,
          playing: item.key == widget.current?.key,
          favourite: library.isFavourite(item),
          onTap: onTap,
          onOptions: () => _options(context, item),
        );
      },
      onSelected: _onSelected,
      onShift: _onShift,
      onOpen: (index) => widget.onPlay(items[index]),
      onOptions: (index) =>
          _options(context, index == null ? null : items[index]),
      onMark: (index) => library.toggleFavourite(items[index]),
      onClose: widget.onClose,
    );
  }

  /// Of a channel, or of the open group.
  void _options(BuildContext context, LibraryChannel? item) => unawaited(
        item != null
            ? widget.actions.showChannel(
                context,
                item,
                library.onAir(item, widget.now),
              )
            : showOptions(
                context,
                title: openShelfName(library),
                subtitle: '${library.sizeOf(library.shelf)} chaînes',
                changes: library,
                options: () => groupOptions(context, library),
              ),
      );
}
