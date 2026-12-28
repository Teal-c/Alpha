import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../../core/models/source.dart';
import '../messages.dart';
import '../source_dialog.dart';
import 'group_options.dart';
import 'options_panel.dart';
import 'title_options.dart';

String _kindOf(Source source) =>
    source.kind == SourceKind.xtream ? 'Xtream' : 'Playlist M3U';

/// A line for each source, which opens its own page.
List<Option> sourceLines(
  BuildContext context,
  Library library,
  Catalogue catalogue,
) =>
    [
      for (final source in library.sources)
        Option(
          Icons.playlist_play_rounded,
          source.name,
          () => unawaited(_showSource(context, library, catalogue, source.id)),
          value: library.failures.containsKey(source.id)
              ? 'À vérifier'
              : _kindOf(source),
          stays: true,
        ),
    ];

/// The groups of [source], by kind. A playlist only has channels.
List<Option> sourceGroupLines(
  BuildContext context,
  Library library,
  Catalogue catalogue,
  Source source,
) =>
    [
      channelGroups(library).option(context, 'Chaînes', source: source.id),
      if (source.kind == SourceKind.xtream)
        for (final kind in TitleKind.values)
          titleGroups(catalogue, kind).option(
            context,
            kind == TitleKind.film ? 'Films' : 'Séries',
            source: source.id,
          ),
    ];

/// As on the site: its groups, then the source itself.
Future<void> _showSource(
  BuildContext context,
  Library library,
  Catalogue catalogue,
  String id,
) {
  // It may be changed, or go, from another device meanwhile.
  Source? now() => library.sources.where((s) => s.id == id).firstOrNull;
  final source = now()!;
  final failure = library.failures[id];
  return showOptions(
    context,
    title: source.name,
    subtitle: failure == null ? _kindOf(source) : failureMessage(failure),
    changes: Listenable.merge([library, catalogue]),
    options: () => switch (now()) {
      null => const [Option.title('Cette source a été retirée.')],
      final source => [
          const Option.title('Groupes affichés'),
          ...sourceGroupLines(context, library, catalogue, source),
          const Option.title('Source'),
          Option(
            Icons.edit_outlined,
            'Modifier',
            () => unawaited(showSourceDialog(context, library, source: source)),
          ),
          Option(
            Icons.delete_outline_rounded,
            'Retirer',
            () => unawaited(_remove(context, library, source)),
          ),
        ],
    },
  );
}

Future<void> _remove(BuildContext context, Library library, Source source) =>
    showOptions(
      context,
      title: 'Retirer ${source.name} ?',
      subtitle: 'Ses chaînes disparaissent de tous vos appareils.',
      changes: library,
      options: () => [
        Option(Icons.arrow_back_rounded, 'Garder', () {}),
        Option(
          Icons.delete_outline_rounded,
          'Retirer partout',
          () => unawaited(library.removeSource(source)),
        ),
      ],
    );
