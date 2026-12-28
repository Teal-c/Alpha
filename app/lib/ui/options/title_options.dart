import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../messages.dart';
import 'group_choice.dart';
import 'options_panel.dart';

/// The groups of films or of series.
GroupChoice titleGroups(Catalogue catalogue, TitleKind kind) => GroupChoice(
      title: kind == TitleKind.film ? 'Groupes de films' : 'Groupes de séries',
      changes: catalogue,
      sources: () => [...catalogue.videoSources],
      picked: () => catalogue.picked,
      groupsOf: (source) => [
        for (final g in catalogue.groupsOf(kind))
          if (g.source == source) g,
      ],
      chosenIn: (source) => catalogue.chosenCount(kind, source),
      sizeOf: (group) => catalogue.sizeOf(kind, group),
      isHidden: (group) => catalogue.isHidden(kind, group),
      hide: (groups, hidden) => catalogue.setHidden(kind, groups, hidden),
      none: () => catalogue.isLoading(kind)
          ? 'Le catalogue se charge…'
          : 'Aucun groupe dans cette source.',
      // From the settings, the catalogue may not have been opened yet.
      prepare: () => unawaited(catalogue.load(kind)),
    );

/// Out of its page: what can be done on [title], and on its own group.
Future<void> showTitleOptions(
  BuildContext context,
  Catalogue catalogue,
  VideoTitle title, {
  required VoidCallback onOpen,
}) =>
    showOptions(
      context,
      title: title.name,
      changes: catalogue,
      options: () => [
        ..._onTitle(catalogue, title, onOpen),
        if (!catalogue.guarded && title.group.isNotEmpty)
          _hideGroup(catalogue, title.kind, title.sourceGroup),
      ],
    );

List<Option> _onTitle(
  Catalogue catalogue,
  VideoTitle title,
  VoidCallback? onOpen,
) =>
    [
      Option(Icons.info_outline_rounded, 'Ouvrir la fiche', onOpen),
      Option(
        Icons.bookmark_outline_rounded,
        'Dans ma liste',
        () => catalogue.toggleList(title),
        checked: catalogue.watching.list.contains(title.key),
        stays: true,
      ),
    ];

Option _hideGroup(Catalogue catalogue, TitleKind kind, SourceGroup group) =>
    Option(
      Icons.visibility_off_outlined,
      'Masquer le groupe ${group.name}',
      () => catalogue.setHidden(kind, [group], true),
    );

/// What can be done on the open group, and on [title] when one is chosen.
Future<void> showCatalogueOptions(
  BuildContext context,
  Catalogue catalogue, {
  VideoTitle? title,
  VoidCallback? onOpen,
}) {
  final kind = catalogue.kind;
  final shelf = catalogue.shelf;
  return showOptions(
    context,
    title: title?.name ?? openTitleShelfName(catalogue),
    changes: catalogue,
    options: () => [
      if (title != null) ..._onTitle(catalogue, title, onOpen),
      if (!catalogue.mine && !catalogue.guarded) ...[
        if (shelf.group case final group?) _hideGroup(catalogue, kind, group),
        titleGroups(catalogue, kind).option(
          context,
          'Gérer les groupes',
          source: shelf.group?.source,
        ),
      ],
    ],
  );
}
