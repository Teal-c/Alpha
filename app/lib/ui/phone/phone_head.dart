import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../options/options_panel.dart';
import '../alpha_theme.dart';
import '../widgets/groups_column.dart' show GroupEntry;

/// The name of a page, and the search at its end.
class PhoneHead extends StatelessWidget {
  const PhoneHead(this.title, {super.key, required this.onSearch});

  final String title;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 52,
        child: Row(
          children: [
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            PhoneIcon(Icons.search_rounded, 'Rechercher', onSearch),
            const SizedBox(width: 6),
          ],
        ),
      );
}

/// A button large enough for a finger.
class PhoneIcon extends StatelessWidget {
  const PhoneIcon(
    this.icon,
    this.label,
    this.onTap, {
    super.key,
    this.color = Tone.text,
    this.size = 25,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: label,
        onPressed: onTap,
        iconSize: size,
        color: color,
        constraints: const BoxConstraints(minWidth: 46, minHeight: 46),
        icon: Icon(icon),
      );
}

/// The group shown, which opens the choice of another one.
class GroupLine extends StatelessWidget {
  const GroupLine({
    super.key,
    required this.name,
    required this.detail,
    required this.entries,
    required this.selected,
    required this.onSelect,
    required this.onOptions,
  });

  final String name;
  final String detail;
  final List<GroupEntry> entries;
  final int selected;
  final ValueChanged<int> onSelect;

  /// The long press.
  final VoidCallback onOptions;

  void _choose(BuildContext context) => unawaited(showOptions(
        context,
        title: 'Groupes',
        changes: const AlwaysStoppedAnimation(0),
        start: selected,
        options: () => [
          for (final (index, entry) in entries.indexed) ...[
            if (entry.source case final source?
                when index == 0 || entries[index - 1].source != source)
              Option.title(source),
            Option(
              index == selected
                  ? Icons.folder_open_rounded
                  : Icons.folder_outlined,
              entry.label,
              () => onSelect(index),
              value: entry.count == null ? null : '${entry.count}',
            ),
          ],
        ],
      ));

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Material(
          color: Tone.raised,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            onTap: () => _choose(context),
            onLongPress: onOptions,
            child: SizedBox(
              height: 44,
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    detail,
                    style: const TextStyle(fontSize: 14, color: Tone.soft),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more_rounded, color: Tone.soft),
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),
        ),
      );
}

/// One choice among a few, side by side.
class PhoneChip extends StatelessWidget {
  const PhoneChip(
    this.label, {
    super.key,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: chosen,
        child: InkWell(
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 36,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: chosen ? Tone.lit : Tone.raised,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                color: chosen ? Tone.onLit : Tone.text,
              ),
            ),
          ),
        ),
      );
}
