import 'package:material_ui/material_ui.dart';

import '../../core/hidden_groups.dart';
import '../../core/models/source.dart';
import '../messages.dart';
import 'options_panel.dart';

/// Groups to show or to hide: those of the channels, of the films or of the
/// series. Always one source at a time: two of them may use the same names.
class GroupChoice {
  const GroupChoice({
    required this.title,
    required this.changes,
    required this.sources,
    required this.picked,
    required this.groupsOf,
    required this.chosenIn,
    required this.sizeOf,
    required this.isHidden,
    required this.hide,
    required this.none,
    this.prepare,
  });

  final String title;
  final Listenable changes;

  /// Those which may have such groups.
  final List<Source> Function() sources;

  /// True when only the ticked groups are shown.
  final bool Function() picked;
  final List<SourceGroup> Function(String source) groupsOf;

  /// How many are ticked when [picked], hidden otherwise.
  final int Function(String source) chosenIn;
  final int Function(SourceGroup group) sizeOf;
  final bool Function(SourceGroup group) isHidden;
  final void Function(Iterable<SourceGroup> groups, bool hidden) hide;
  final String Function() none;

  /// What is not read yet, once the choice is asked for.
  final VoidCallback? prepare;

  String? _value(Iterable<Source> among) {
    final count = among.fold(0, (sum, s) => sum + chosenIn(s.id));
    if (picked()) return shownGroupsName(count);
    return count == 0 ? null : hiddenGroupsName(count);
  }

  /// Opens the groups of [source]. Without it, asks which one, unless there is
  /// only one.
  Option option(BuildContext context, String label, {String? source}) {
    final all = sources();
    final among =
        source == null ? all : [for (final s in all) if (s.id == source) s];
    return Option(
      Icons.folder_outlined,
      label,
      () => among.length == 1
          ? showOf(context, among.single)
          : _askSource(context),
      value: _value(among),
      stays: true,
    );
  }

  Future<void> _askSource(BuildContext context) {
    prepare?.call();
    return showOptions(
      context,
      title: title,
      subtitle: 'Choisissez une source.',
      changes: changes,
      options: () => [
        for (final source in sources())
          Option(
            Icons.playlist_play_rounded,
            source.name,
            () => showOf(context, source),
            value: _value([source]),
            stays: true,
          ),
      ],
    );
  }

  Future<void> showOf(BuildContext context, Source source) {
    prepare?.call();
    const rule = 'Seuls les groupes cochés s’affichent.';
    return showOptions(
      context,
      title: title,
      subtitle: sources().length > 1 ? '${source.name}\n$rule' : rule,
      changes: changes,
      options: () => _lines(groupsOf(source.id)),
    );
  }

  List<Option> _lines(List<SourceGroup> groups) => [
        if (groups.isEmpty)
          Option.title(none())
        else ...[
          Option(
            Icons.done_all_rounded,
            'Tout afficher',
            () => hide(groups, false),
            stays: true,
          ),
          Option(
            Icons.remove_done_rounded,
            'Tout masquer',
            () => hide(groups, true),
            stays: true,
          ),
          for (final group in groups)
            Option(
              null,
              group.name,
              () => hide([group], !isHidden(group)),
              checked: !isHidden(group),
              value: '${sizeOf(group)}',
              stays: true,
            ),
        ],
      ];
}
