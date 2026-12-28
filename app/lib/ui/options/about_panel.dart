import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../opened_title.dart';
import '../press.dart';
import '../alpha_theme.dart';
import '../widgets/people_list.dart';
import '../widgets/slide_to.dart';
import 'options_panel.dart';

/// All that is known of a title: the whole story, who made it, who plays.
Future<void> showAbout(
  BuildContext context,
  OpenedTitle opened,
) =>
    showSidePanel(context, (_) => AboutPanel(opened));

/// Up and Down read on; OK or Back closes.
class AboutPanel extends StatefulWidget {
  const AboutPanel(this.opened, {super.key});

  final OpenedTitle opened;

  @override
  State<AboutPanel> createState() => _AboutPanelState();
}

class _AboutPanelState extends State<AboutPanel> {
  static const _step = 180.0;

  final _text = ScrollController();

  OpenedTitle get _opened => widget.opened;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _text.slideTo(_text.offset - _step);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _text.slideTo(_text.offset + _step);
    } else if (event is KeyDownEvent &&
        (Press.isOk(key) ||
            Press.isBack(key) ||
            key == LogicalKeyboardKey.arrowLeft)) {
      Navigator.of(context).pop();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final people = _opened.people;
    return Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: SingleChildScrollView(
          controller: _text,
          padding: const EdgeInsets.fromLTRB(28, 32, 28, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _opened.title.name,
                style: const TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_opened.plot.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  _opened.plot,
                  style: const TextStyle(fontSize: 18, height: 1.5),
                ),
              ],
              for (final (label, names) in [
                (_opened.isFilm ? 'Réalisation' : 'Création', _opened.makers),
              ])
                if (names.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    label,
                    style: TextStyle(fontSize: 15, color: Tone.accent),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    // Some sources forget the space.
                    names.replaceAll(RegExp(r'\s*,\s*'), ', '),
                    style: const TextStyle(
                      fontSize: 17,
                      height: 1.45,
                      color: Tone.soft,
                    ),
                  ),
                ],
              if (people.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Avec',
                  style: TextStyle(fontSize: 15, color: Tone.accent),
                ),
                const SizedBox(height: 4),
                PeopleList(people),
              ],
              if (_opened.facts != null) ...[
                const SizedBox(height: 24),
                const TmdbNotice(),
              ],
            ],
          ),
        ),
      );
  }
}
