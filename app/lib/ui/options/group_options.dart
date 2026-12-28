import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/shelf.dart';
import '../messages.dart';
import 'arrange_panel.dart';
import 'group_choice.dart';
import 'options_panel.dart';

/// Sorting, visibility and favourites of the open group.
List<Option> groupOptions(BuildContext context, Library library) {
  final favourites = library.shelf.isFavourites;
  final arranged = favourites && library.hasArrangedFavourites;
  return [
    // First, arranged or not: coming back from there, the arrows are still on it.
    if (favourites && library.favourites.length > 1)
      Option(
        Icons.swap_vert_rounded,
        'Ranger les favoris',
        () => showArrangeFavourites(context, library),
        stays: true,
      ),
    // It would change nothing in a list arranged by hand.
    if (!arranged)
      Option(
        Icons.sort_rounded,
        'Ordre des chaînes',
        () => library.sortBy(ChannelOrder.values[
            (library.order.index + 1) % ChannelOrder.values.length]),
        value: orderName(library.order),
        stays: true,
      ),
    if (arranged)
      Option(
        Icons.restart_alt_rounded,
        'Oublier mon rangement',
        () => library.arrangeFavourites(const []),
        stays: true,
      ),
    if (!library.guarded) ..._choices(context, library),
  ];
}

List<Option> _choices(BuildContext context, Library library) {
  final group = library.shelf.group;
  return [
    Option(
      Icons.star_outline_rounded,
      'Choisir les favoris du groupe',
      () => _tick(
        context,
        library,
        title: 'Favoris',
        isOn: library.isFavourite,
        change: library.toggleFavourite,
      ),
      stays: true,
    ),
    Option(
      Icons.checklist_rounded,
      'Choisir les chaînes visibles',
      () => _tick(
        context,
        library,
        title: 'Chaînes visibles',
        isOn: (c) => !library.hiddenChannels.contains(c.key),
        change: (c) => library.setChannelHidden(
          c,
          !library.hiddenChannels.contains(c.key),
        ),
      ),
      stays: true,
    ),
    if (group != null)
      Option(
        Icons.visibility_off_outlined,
        'Masquer ce groupe',
        () => library.setGroupHidden(group, true),
      ),
    channelGroups(library)
        .option(context, 'Gérer les groupes', source: group?.source),
  ];
}

GroupChoice channelGroups(Library library) {
  Iterable<SourceGroup> of(String source) =>
      library.allGroups.where((g) => g.source == source);
  return GroupChoice(
    title: 'Groupes de chaînes',
    changes: library,
    sources: () => library.sources,
    picked: () => library.picked,
    groupsOf: (source) => [...of(source)],
    chosenIn: (source) => of(source)
        .where((g) => library.isGroupHidden(g) != library.picked)
        .length,
    sizeOf: (group) => library.sizeOf(Shelf.group(group)),
    isHidden: library.isGroupHidden,
    hide: library.setGroupsHidden,
    none: () => library.loading
        ? 'Les chaînes se chargent…'
        : 'Aucun groupe dans cette source.',
  );
}

Future<void> _tick(
  BuildContext context,
  Library library, {
  required String title,
  required bool Function(LibraryChannel) isOn,
  required ValueChanged<LibraryChannel> change,
}) {
  // Fixed while the panel is open: a line must not vanish under the finger.
  final channels = library.wholeShelf;
  return showOptions(
    context,
    title: title,
    subtitle: openShelfName(library),
    changes: library,
    options: () => [
      for (final item in channels)
        Option(
          null,
          item.name,
          () => change(item),
          checked: isOn(item),
          stays: true,
        ),
    ],
  );
}
