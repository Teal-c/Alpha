import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/library.dart';
import '../phone/phone.dart';
import '../press.dart';
import '../alpha_theme.dart';
import '../widgets/slide_to.dart';
import 'options_panel.dart';

/// Puts the favourites in the order of the person.
Future<void> showArrangeFavourites(BuildContext context, Library library) =>
    showSidePanel(context, (_) => ArrangePanel(library: library));

/// With the arrows: OK takes a channel, Up and Down move it, OK puts it down.
/// With a finger or the mouse: by its handle.
class ArrangePanel extends StatefulWidget {
  const ArrangePanel({super.key, required this.library});

  final Library library;

  @override
  State<ArrangePanel> createState() => _ArrangePanelState();
}

class _ArrangePanelState extends State<ArrangePanel> {
  static const _height = 58.0;

  final _rows = ScrollController();

  /// Fixed while the panel is open, but for what is moved here.
  late final List<LibraryChannel> _items = widget.library.arrangedFavourites;
  int _index = 0;
  bool _held = false;

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _save() => widget.library
      .arrangeFavourites([for (final item in _items) item.key]);

  void _place(int from, int to) {
    setState(() {
      _items.insert(to, _items.removeAt(from));
      _index = to;
    });
  }

  void _move(int step, {bool repeats = false}) {
    final to = around(_index, step, _items.length, held: repeats);
    _held ? _place(_index, to) : setState(() => _index = to);
    final view = _rows.position.viewportDimension;
    _rows.slideTo((to + 0.5) * _height - view / 2, milliseconds: 120);
  }

  void _take() {
    setState(() => _held = !_held);
    if (!_held) _save();
  }

  /// What is in the hand is put down first.
  void _back() => _held ? _take() : Navigator.of(context).pop();

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final repeats = event is KeyRepeatEvent;
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, repeats: repeats);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, repeats: repeats);
    } else if (repeats) {
      // The OK that opened the panel is often still held.
      return KeyEventResult.handled;
    } else if (Press.isOk(key)) {
      _take();
    } else if (Press.isBack(key) || key == LogicalKeyboardKey.arrowLeft) {
      _back();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final phone = Phone.of(context);
    final help = phone
        ? 'Glissez une chaîne par sa poignée.'
        : _held
            ? 'Haut et Bas pour la déplacer, OK pour la poser.'
            : 'OK pour prendre une chaîne.';
    return PopScope(
      canPop: !_held,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _held) _take();
      },
      child: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(28, phone ? 20 : 32, 28, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ranger les favoris',
                    style: TextStyle(
                      fontSize: phone ? 20 : 25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    help,
                    style: TextStyle(
                      fontSize: phone ? 15 : 16,
                      color: Tone.soft,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ReorderableListView.builder(
                scrollController: _rows,
                buildDefaultDragHandles: false,
                itemExtent: _height,
                itemCount: _items.length,
                onReorderItem: (from, to) {
                  _place(from, to);
                  _save();
                },
                itemBuilder: (_, index) => _row(index, phone: phone),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(int index, {required bool phone}) {
    final item = _items[index];
    final lit = index == _index && !phone;
    final held = lit && _held;
    final back = held ? Tone.accent : (lit ? Tone.lit : null);
    final color = back == null ? Tone.text : Tone.over(back);
    return Container(
      key: ValueKey(item.key),
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: back,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 16,
                color: back == null ? Tone.soft : color,
              ),
            ),
          ),
          Expanded(
            child: Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: phone ? 17 : 18, color: color),
            ),
          ),
          ReorderableDragStartListener(
            index: index,
            child: SizedBox(
              width: 52,
              height: double.infinity,
              child: Icon(
                held ? Icons.swap_vert_rounded : Icons.drag_handle_rounded,
                size: 24,
                color: back == null ? Tone.soft : color,
                semanticLabel: 'Déplacer ${item.name}',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
