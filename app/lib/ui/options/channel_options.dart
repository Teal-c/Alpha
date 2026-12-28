import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/agenda.dart';
import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../../core/sources/catchup_url.dart';
import '../messages.dart';
import '../phone/phone.dart';
import 'group_options.dart';
import 'options_panel.dart';
import 'text_prompt.dart';

/// What the panels can do. Given by the stage, used by every screen.
class ChannelActions {
  const ChannelActions({
    required this.library,
    required this.agenda,
    required this.play,
    required this.search,
    required this.settings,
    this.programmes,
  });

  final Library library;
  final Agenda agenda;
  final void Function(LibraryChannel item, [Programme? replay]) play;
  final VoidCallback search;
  final VoidCallback settings;

  /// Shows those of a channel, on a phone: elsewhere they are beside it.
  final ValueChanged<LibraryChannel>? programmes;

  /// The long press: everything about a programme, its channel, its group.
  Future<void> showChannel(
    BuildContext context,
    LibraryChannel item,
    Programme? programme,
  ) =>
      showOptions(
        context,
        title: item.name,
        subtitle: programme?.title ?? '',
        changes: Listenable.merge([library, agenda]),
        options: () => [
          ..._programme(item, programme),
          const Option.title('Chaîne'),
          if (programmes case final show? when Phone.of(context))
            Option(
              Icons.view_timeline_outlined,
              'Voir ses programmes',
              () => show(item),
            ),
          ..._channel(context, item),
          Option.title('Groupe : ${openShelfName(library)}'),
          ...groupOptions(context, library),
          const Option.title('Alpha'),
          Option(Icons.search_rounded, 'Rechercher', search),
          Option(Icons.tune_rounded, 'Réglages', settings),
        ],
      );

  /// The short press on a programme: live, once more, or when it comes.
  void openProgramme(
    BuildContext context,
    LibraryChannel item,
    Programme programme,
    DateTime now,
  ) {
    if (programme.isOnAirAt(now)) {
      play(item);
    } else if (canReplay(item.channel, programme, now)) {
      play(item, programme);
    } else if (programme.start.isAfter(now)) {
      unawaited(showProgramme(context, item, programme));
    }
  }

  /// The short press on a programme to come.
  Future<void> showProgramme(
    BuildContext context,
    LibraryChannel item,
    Programme programme,
  ) =>
      showOptions(
        context,
        title: programme.title,
        subtitle: '${item.name}, ${dayName(programme.start, DateTime.now())}, '
            '${timeRange(programme)}',
        changes: agenda,
        options: () => _programme(item, programme),
      );

  List<Option> _programme(LibraryChannel item, Programme? programme) {
    final now = DateTime.now().toUtc();
    if (programme == null || programme.isOnAirAt(now)) {
      return [
        Option(Icons.play_arrow_rounded, 'Regarder', () => play(item)),
        if (programme != null && canReplay(item.channel, programme, now))
          Option(
            Icons.replay_rounded,
            'Reprendre au début',
            () => play(item, programme),
          ),
      ];
    }
    if (programme.start.isBefore(now)) {
      return [
        if (canReplay(item.channel, programme, now))
          Option(
            Icons.history_rounded,
            'Revoir',
            () => play(item, programme),
          ),
      ];
    }
    final plan = agenda.planFor(item, programme);
    return [
      plan == null
          ? Option(
              Icons.notifications_none_rounded,
              'Me le rappeler',
              () => agenda.add(item, programme),
            )
          : Option(
              Icons.close_rounded,
              'Annuler le rappel',
              () => agenda.remove(plan),
            ),
    ];
  }

  List<Option> _channel(BuildContext context, LibraryChannel item) {
    final favourite = library.isFavourite(item);
    return [
      Option(
        favourite ? Icons.star_rounded : Icons.star_outline_rounded,
        favourite ? 'Retirer des favoris' : 'Ajouter aux favoris',
        () => library.toggleFavourite(item),
      ),
      if (!library.guarded) ...[
        Option(
          Icons.edit_outlined,
          'Renommer la chaîne',
          () => _rename(context, item),
        ),
        Option(
          Icons.visibility_off_outlined,
          'Masquer la chaîne',
          () => library.setChannelHidden(item, true),
        ),
      ],
    ];
  }

  Future<void> _rename(BuildContext context, LibraryChannel item) async {
    final name = await askText(
      context,
      title: 'Renommer la chaîne',
      initial: item.name,
      help: 'Vide : nom d’origine, « ${item.channel.name} »',
    );
    if (name != null) library.rename(item, name);
  }
}
