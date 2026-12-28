import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../widgets/channel_tile.dart';
import '../widgets/poster.dart';

enum HomeRowKind { favourites, recents, films, series }

/// Where the arrows were on the home page, to find it again after a title.
class HomePlace {
  /// Null for the picture.
  HomeRowKind? row;
  final tiles = <HomeRowKind, int>{};
}

/// One line of the home page.
sealed class HomeRow {
  const HomeRow(this.kind, this.title);

  final HomeRowKind kind;
  final String title;

  /// Null while they load.
  int? get count;
  double get width;
  double get height;
}

class ChannelsRow extends HomeRow {
  const ChannelsRow(super.kind, super.title, this.items);

  final List<LibraryChannel> items;

  @override
  int get count => items.length;
  @override
  double get width => 160;
  @override
  double get height => ChannelTile.heightOf(width);
}

/// Without any favourite: the way to the channels.
class NoFavouriteRow extends HomeRow {
  const NoFavouriteRow() : super(HomeRowKind.favourites, 'Favoris');

  @override
  int get count => 1;
  @override
  double get width => 160;
  @override
  double get height => ChannelTile.heightOf(width);
}

class TitlesRow extends HomeRow {
  const TitlesRow(super.kind, super.title, this.titles);

  /// Null while they load.
  final List<VideoTitle>? titles;

  @override
  int? get count => titles?.length;
  @override
  double get width => 120;
  @override
  double get height => PosterTile.heightOf(width);
}

const _mostRecents = 20;

/// The lines of the home page, without those that have nothing to show.
/// The channel [above], on the picture, is not among the recent ones.
List<HomeRow> homeRows(
  Library library,
  Catalogue catalogue, {
  required String? above,
}) {
  final favourites = library.favouritesByUse;
  final recents = library.recents
      .where((c) => c.key != above)
      .take(_mostRecents)
      .toList();
  TitlesRow? titles(HomeRowKind row, String title, TitleKind kind) {
    final newest = catalogue.newest(kind);
    if (newest.isNotEmpty) return TitlesRow(row, title, newest);
    return catalogue.isLoading(kind) ? TitlesRow(row, title, null) : null;
  }

  return [
    favourites.isEmpty
        ? const NoFavouriteRow()
        : ChannelsRow(HomeRowKind.favourites, 'Favoris', favourites),
    if (recents.isNotEmpty)
      ChannelsRow(HomeRowKind.recents, 'Récents', recents),
    if (catalogue.available) ...[
      ?titles(HomeRowKind.films, 'Derniers films ajoutés', TitleKind.film),
      ?titles(
        HomeRowKind.series,
        'Dernières séries ajoutées',
        TitleKind.series,
      ),
    ],
  ];
}
