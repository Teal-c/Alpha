import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../options/title_options.dart';
import '../widgets/main_menu.dart';
import '../widgets/poster.dart';
import '../widgets/wall.dart';
import 'title_page.dart';

/// Films or series: the groups on the left, the posters, then a page for the
/// title chosen.
class CatalogueLayer extends StatelessWidget {
  const CatalogueLayer({
    super.key,
    required this.catalogue,
    required this.title,
    this.episodeKey,
    required this.menu,
    required this.onTitle,
    required this.onPlay,
    required this.onClose,
  });

  final Catalogue catalogue;
  final VideoTitle? title;
  final String? episodeKey;
  final List<MenuEntry> menu;
  final ValueChanged<VideoTitle?> onTitle;
  final void Function(Feature video, Duration from) onPlay;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
        color: Tone.ground,
        child: switch (title) {
          final title? => TitlePage(
              key: ValueKey(title.key),
              catalogue: catalogue,
              title: title,
              episodeKey: episodeKey,
              onPlay: onPlay,
              onClose: () => onTitle(null),
            ),
          null => PosterWall(
              key: ValueKey((catalogue.kind, catalogue.mine)),
              catalogue: catalogue,
              menu: menu,
              onTitle: onTitle,
              onClose: onClose,
            ),
        },
      );
}

/// The titles of the open shelf, or the list of the person, which has no
/// groups.
class PosterWall extends StatelessWidget {
  const PosterWall({
    super.key,
    required this.catalogue,
    required this.menu,
    required this.onTitle,
    required this.onClose,
  });

  final Catalogue catalogue;
  final List<MenuEntry> menu;
  final ValueChanged<VideoTitle?> onTitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final titles = catalogue.visible;
    final mine = catalogue.mine;
    return Wall(
      menu: menu,
      title: mine
          ? 'Ma liste'
          : catalogue.kind == TitleKind.film
              ? 'Films'
              : 'Séries',
      detail: '${mine ? '' : '${openTitleShelfName(catalogue)}, '}'
          '${titles.length} titre${titles.length > 1 ? 's' : ''}',
      empty: catalogue.loading
          ? 'Le catalogue se charge…'
          : catalogue.failed
              ? 'La source ne répond pas.'
              : mine
                  ? 'Vide pour l’instant. Touche F sur un film ou une série, '
                      'ou « Ajouter à ma liste » dans sa fiche.'
                  : 'Rien ici pour le moment.',
      place: (mine ? null : catalogue.kind, catalogue.shelf),
      groups: mine ? null : titleGroupEntries(catalogue),
      group: catalogue.shelves.indexOf(catalogue.shelf),
      onGroup: (index) => catalogue.show(catalogue.shelves[index]),
      count: titles.length,
      wanted: 140,
      heightOf: PosterTile.heightOf,
      tile: (index, {required width, required lit, required onTap}) =>
          PosterTile(
        titles[index],
        width: width,
        lit: lit,
        progress: catalogue.watching.of(titles[index].key)?.progress ?? 0,
        listed: catalogue.watching.list.contains(titles[index].key),
        onTap: onTap,
        onOptions: () => unawaited(showCatalogueOptions(
          context,
          catalogue,
          title: titles[index],
          onOpen: () => onTitle(titles[index]),
        )),
      ),
      onOpen: (index) => onTitle(titles[index]),
      onSelected: (index, {required chosen}) =>
          catalogue.glance(chosen ? titles.elementAtOrNull(index) : null),
      onOptions: (index) {
        final title = index == null ? null : titles[index];
        unawaited(showCatalogueOptions(
          context,
          catalogue,
          title: title,
          onOpen: title == null ? null : () => onTitle(title),
        ));
      },
      onMark: (index) => catalogue.toggleList(titles[index]),
      onClose: onClose,
    );
  }
}
