import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../alpha_theme.dart';
import '../press.dart';

/// [here] marks the page being shown.
typedef MenuEntry = ({
  IconData icon,
  String label,
  bool here,
  VoidCallback run,
});

/// The main menu, the same on every page: a thin rail of icons, wide when
/// the arrows reach it. It takes the keys while [open].
class MainMenu extends StatefulWidget {
  const MainMenu({
    super.key,
    required this.entries,
    required this.open,
    required this.onInside,
    required this.onClose,
  });

  static const narrowWidth = 64.0;
  static const wideWidth = 250.0;

  final List<MenuEntry> entries;
  final bool open;

  /// Back into the page.
  final VoidCallback onInside;

  /// Back to the picture.
  final VoidCallback onClose;

  @override
  State<MainMenu> createState() => _MainMenuState();
}

class _MainMenuState extends State<MainMenu> {
  final _keys = FocusNode(debugLabel: 'menu');
  late int _index = _here;

  int get _here =>
      widget.entries.indexWhere((e) => e.here).clamp(0, 1 << 30);

  @override
  void didUpdateWidget(MainMenu old) {
    super.didUpdateWidget(old);
    if (!widget.open || old.open) return;
    _index = _here;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.open) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _keys.dispose();
    super.dispose();
  }

  void _move(int step, bool held) => setState(
        () => _index = around(_index, step, widget.entries.length, held: held),
      );

  void _run(MenuEntry entry) => entry.here ? widget.onInside() : entry.run();

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!widget.open || event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      if (event is KeyDownEvent) _run(widget.entries[_index]);
    } else if (Press.isBack(key)) {
      if (event is KeyDownEvent) widget.onClose();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      widget.onInside();
    } else if (key != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        canRequestFocus: widget.open,
        onKeyEvent: _onKey,
        child: AnimatedContainer(
          duration: slideTime,
          curve: slideCurve,
          width: widget.open ? MainMenu.wideWidth : MainMenu.narrowWidth,
          color: Tone.panel,
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 18),
            children: [
              for (final (index, entry) in widget.entries.indexed)
                _row(entry, widget.open && index == _index),
            ],
          ),
        ),
      );

  Widget _row(MenuEntry entry, bool lit) => Semantics(
        button: true,
        selected: entry.here,
        label: entry.label,
        excludeSemantics: true,
        onTap: () => _run(entry),
        child: Tooltip(
          message: widget.open ? '' : entry.label,
          child: InkWell(
            canRequestFocus: false,
            onTap: () => _run(entry),
            child: Container(
              height: 48,
              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: lit ? Tone.lit : null,
                borderRadius: BorderRadius.circular(8),
              ),
              // The label is cut by the edge while the menu opens.
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.centerLeft,
                  minWidth: 0,
                  maxWidth: MainMenu.wideWidth - 16,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Icon(
                          entry.icon,
                          size: 24,
                          color: lit
                              ? Tone.onLit
                              : entry.here
                                  ? Tone.text
                                  : Tone.soft,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        entry.label,
                        style: TextStyle(
                          fontSize: 18,
                          color: lit ? Tone.onLit : Tone.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
