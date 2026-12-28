import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/models/title_facts.dart';
import '../alpha_theme.dart';
import 'people_list.dart';
import 'slide_to.dart';

/// Who plays in a title, side by side under its story. The keys are for the
/// page: it says who is chosen, or nobody.
class PeopleRow extends StatefulWidget {
  const PeopleRow(
    this.people, {
    super.key,
    this.selected,
    this.margin = 0,
    required this.onTap,
  });

  static const height = 56.0;
  static const _step = 206.0;

  final List<Person> people;
  final int? selected;

  /// Before the first one, on a page that goes to its edges.
  final double margin;
  final VoidCallback onTap;

  @override
  State<PeopleRow> createState() => _PeopleRowState();
}

class _PeopleRowState extends State<PeopleRow> {
  final _tiles = ScrollController();

  @override
  void didUpdateWidget(PeopleRow old) {
    super.didUpdateWidget(old);
    final selected = widget.selected;
    // The one before stays in view: there is something on the left.
    if (selected != null && selected != old.selected) {
      _tiles.slideTo((selected - 1) * PeopleRow._step, milliseconds: 160);
    }
  }

  @override
  void dispose() {
    _tiles.dispose();
    super.dispose();
  }

  void _page(int way) =>
      _tiles.slideTo(_tiles.offset + way * 3 * PeopleRow._step);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: PeopleRow.height,
        child: Row(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _tiles,
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: widget.margin),
                itemExtent: PeopleRow._step,
                itemCount: widget.people.length,
                itemBuilder: (_, index) => _tile(
                  widget.people[index],
                  lit: index == widget.selected,
                ),
              ),
            ),
            // A mouse has no left nor right.
            if (!Platform.isAndroid && widget.people.length > 3)
              ExcludeFocus(
                child: Row(
                  children: [
                    _arrow(Icons.chevron_left_rounded, 'Acteurs précédents', -1),
                    _arrow(Icons.chevron_right_rounded, 'Acteurs suivants', 1),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _arrow(IconData icon, String label, int way) => IconButton(
        tooltip: label,
        onPressed: () => _page(way),
        iconSize: 24,
        color: Tone.soft,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon),
      );

  Widget _tile(Person person, {required bool lit}) => Semantics(
        button: true,
        selected: lit,
        child: InkWell(
          canRequestFocus: false,
          onTap: widget.onTap,
          child: Container(
            margin: const EdgeInsets.only(right: 10),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: lit ? Tone.lit : Tone.panel.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 42,
                  height: PeopleRow.height,
                  child: Face(person.photo, width: 42),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (text, size, color) in [
                        (person.name, 15.0, lit ? Tone.onLit : Tone.text),
                        (person.role, 13.0, lit ? Tone.onLit : Tone.soft),
                      ])
                        if (text.isNotEmpty)
                          Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: size, color: color),
                          ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      );
}
