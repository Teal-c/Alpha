import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../alpha_theme.dart';
import '../widgets/channel_tile.dart';
import '../widgets/poster.dart';
import '../widgets/tile_frame.dart';
import 'home_rows.dart';

/// The tile [index] of a line of the home page.
class HomeTile extends StatelessWidget {
  const HomeTile(
    this.row,
    this.index, {
    super.key,
    required this.library,
    required this.catalogue,
    required this.current,
    required this.now,
    required this.lit,
    required this.onTap,
    required this.onOptions,
  });

  final HomeRow row;
  final int index;
  final Library library;
  final Catalogue catalogue;

  /// The channel on the picture.
  final LibraryChannel? current;
  final DateTime now;
  final bool lit;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) => switch (row) {
        ChannelsRow(:final items) => ChannelTile(
            items[index],
            programme: library.onAir(items[index], now),
            now: now,
            lit: lit,
            playing: items[index].key == current?.key,
            favourite: false,
            onTap: onTap,
            onOptions: onOptions,
          ),
        TitlesRow(:final titles, :final width) => PosterTile(
            titles![index],
            width: width,
            lit: lit,
            progress: catalogue.watching.of(titles[index].key)?.progress ?? 0,
            listed: catalogue.watching.list.contains(titles[index].key),
            onTap: onTap,
            onOptions: onOptions,
          ),
        NoFavouriteRow() => TileFrame(
            label: 'Aucun favori',
            detail: 'Voir les chaînes',
            lit: lit,
            onTap: onTap,
            picture: const ColoredBox(
              color: Tone.raised,
              child: Center(
                child: Icon(
                  Icons.star_outline_rounded,
                  size: 40,
                  color: Tone.soft,
                ),
              ),
            ),
          ),
      };
}
