import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'slide_to.dart';

/// [source] is told when there are several.
typedef GroupEntry = ({String? source, String label, int? count});

/// The groups, under the name of their source when there are several. Moving
/// along them opens each one at once.
class GroupsColumn extends StatefulWidget {
  const GroupsColumn({
    super.key,
    required this.entries,
    required this.selected,
    required this.lit,
    required this.onSelect,
    this.onOptions,
  });

  static const width = 280.0;

  final List<GroupEntry> entries;
  final int selected;

  /// True when the arrows act on this column.
  final bool lit;
  final ValueChanged<int> onSelect;
  final ValueChanged<int>? onOptions;

  @override
  State<GroupsColumn> createState() => _GroupsColumnState();
}

class _GroupsColumnState extends State<GroupsColumn> {
  static const _height = 52.0;

  final _rows = ScrollController();
  int? _seen;

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  /// The place of each entry, and null for the name of a source.
  late List<int?> _lines;

  void _arrange() {
    final entries = widget.entries;
    _lines = [
      for (var i = 0; i < entries.length; i++) ...[
        if (entries[i].source case final source?
            when i == 0 || entries[i - 1].source != source)
          null,
        i,
      ],
    ];
  }

  void _reveal(int entry) {
    if (!mounted || !_rows.hasClients) return;
    final index = _lines.indexOf(entry);
    final view = _rows.position.viewportDimension;
    _rows.slideTo((index + 0.5) * _height - view / 2);
  }

  @override
  Widget build(BuildContext context) {
    _arrange();
    if (widget.selected != _seen) {
      _seen = widget.selected;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _reveal(widget.selected));
    }
    return ColoredBox(
      color: Tone.ground,
      child: ListView.builder(
        controller: _rows,
        padding: const EdgeInsets.symmetric(vertical: 18),
        itemExtent: _height,
        itemCount: _lines.length,
        itemBuilder: (_, line) => switch (_lines[line]) {
          null => _source(widget.entries[_lines[line + 1]!].source!),
          final index => _row(widget.entries[index], index),
        },
      ),
    );
  }

  Widget _source(String name) => Container(
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.fromLTRB(26, 0, 14, 8),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 16, color: Tone.accent),
        ),
      );

  Widget _row(GroupEntry entry, int index) {
    final open = index == widget.selected;
    final lit = open && widget.lit;
    return Semantics(
      button: true,
      selected: open,
      child: InkWell(
        canRequestFocus: false,
        onTap: () => widget.onSelect(index),
        onLongPress: () => widget.onOptions?.call(index),
        onSecondaryTap: () => widget.onOptions?.call(index),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: lit
                ? Tone.lit
                : open
                    ? Tone.raised
                    : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  entry.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 18,
                    color: lit ? Tone.onLit : Tone.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (entry.count case final count?)
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 14,
                    color: lit ? Tone.onLit : Tone.soft,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
