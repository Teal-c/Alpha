import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../phone/phone.dart';
import '../press.dart';
import '../alpha_theme.dart';
import 'kept_image.dart';
import 'main_menu.dart';
import 'pane.dart';
import 'slide_to.dart';

/// [picture] takes the place of the icon when there is one.
typedef Line = ({
  IconData icon,
  Color color,
  Uri? picture,
  String title,
  String detail,
  double progress,
  VoidCallback run,
  VoidCallback options,
});

typedef LineSection = (String title, List<Line> lines);

/// A page of the main menu made of lines under titles. OK runs a line, held
/// it shows its options.
class LinesPage extends StatefulWidget {
  const LinesPage({
    super.key,
    required this.title,
    required this.empty,
    required this.sections,
    required this.menu,
    required this.onClose,
    this.pictured = false,
  });

  final String title;

  /// Said when there is no line.
  final String empty;
  final List<LineSection> sections;
  final List<MenuEntry> menu;
  final VoidCallback onClose;

  /// Higher lines, with room for a poster.
  final bool pictured;

  @override
  State<LinesPage> createState() => _LinesPageState();
}

class _LinesPageState extends State<LinesPage> {
  static const _titleHeight = 52.0;

  final _keys = FocusNode(debugLabel: 'lines');
  final _ok = Press();
  final _rows = ScrollController();
  bool _onMenu = false;
  int _index = 0;

  bool get _phone => Phone.of(context);
  double get _rowHeight => widget.pictured ? 96 : 72;
  List<Line> get _lines => [for (final (_, lines) in widget.sections) ...lines];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    super.dispose();
  }

  void _toMenu(bool value) {
    if (!value) _keys.requestFocus();
    setState(() => _onMenu = value);
  }

  /// The middle of a line, under the titles that come before it.
  double _middleOf(int index) {
    var titles = 0, before = 0;
    for (final (_, lines) in widget.sections) {
      if (before > index) break;
      titles++;
      before += lines.length;
    }
    return titles * _titleHeight + (index + 0.5) * _rowHeight;
  }

  void _move(int step, int count, bool held) {
    if (count == 0) return;
    setState(() => _index = around(_index, step, count, held: held));
    _rows.slideTo(_middleOf(_index) - _rows.position.viewportDimension / 2);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_onMenu) return KeyEventResult.ignored;
    final lines = _lines;
    final line = lines.elementAtOrNull(_index);
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _ok.handle(
        event,
        short: () => line?.run(),
        long: () => line?.options(),
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final held = event is KeyRepeatEvent;
    if (Press.isBack(key) || key == LogicalKeyboardKey.arrowLeft) {
      if (event is KeyDownEvent) _toMenu(true);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, lines.length, held);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, lines.length, held);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _move(-6, lines.length, held);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _move(6, lines.length, held);
    } else if (key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.contextMenu) {
      line?.options();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: Material(
          color: Tone.ground,
          child: Row(
            children: [
              // A phone has it at the bottom.
              if (!_phone)
                MainMenu(
                  entries: widget.menu,
                  open: _onMenu,
                  onInside: () => _toMenu(false),
                  onClose: widget.onClose,
                ),
              Expanded(child: _page()),
            ],
          ),
        ),
      );

  Widget _page() {
    // Titles and lines in one list: only those on the screen are built.
    var next = 0;
    final rows = <(String?, Line?, int)>[
      for (final (title, lines) in widget.sections) ...[
        (title, null, 0),
        for (final line in lines) (null, line, next++),
      ],
    ];
    if (_index >= next) _index = next == 0 ? 0 : next - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: _phone
              ? const EdgeInsets.fromLTRB(16, 12, 16, 4)
              : const EdgeInsets.fromLTRB(42, 28, 36, 6),
          child: Text(
            widget.title,
            style: TextStyle(
              fontSize: _phone ? 24 : 30,
              fontWeight: _phone ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
        if (next == 0)
          Padding(
            padding: EdgeInsets.fromLTRB(_phone ? 16 : 42, 20, 16, 0),
            child: Text(
              widget.empty,
              style:
                  const TextStyle(fontSize: 18, height: 1.4, color: Tone.soft),
            ),
          )
        else
          Expanded(
            child: ListView.builder(
              controller: _rows,
              padding: _phone
                  ? const EdgeInsets.fromLTRB(10, 0, 10, 12)
                  : const EdgeInsets.fromLTRB(28, 0, 28, 24),
              itemCount: rows.length,
              itemExtentBuilder: (index, _) =>
                  rows.elementAtOrNull(index)?.$1 == null
                      ? _rowHeight
                      : _titleHeight,
              itemBuilder: (_, index) => switch (rows[index]) {
                (_, final line?, final place) => _row(line, place),
                (final title, _, _) => Container(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    alignment: Alignment.bottomLeft,
                    child: Text(
                      title ?? '',
                      style: TextStyle(fontSize: 17, color: Tone.accent),
                    ),
                  ),
              },
            ),
          ),
      ],
    );
  }

  Widget _row(Line line, int index) {
    final lit = !_phone && !_onMenu && index == _index;
    return Semantics(
      button: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: line.run,
        onLongPress: line.options,
        onSecondaryTap: line.options,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: lit ? Tone.lit : Tone.panel,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              _leading(line, lit),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (text, size, color) in [
                      (line.title, 19.0, lit ? Tone.onLit : Tone.text),
                      (line.detail, 15.0, lit ? Tone.onLit : Tone.soft),
                    ])
                      Text(
                        text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: size, color: color),
                      ),
                  ],
                ),
              ),
              if (line.progress > 0)
                SizedBox(
                  width: _phone ? 56 : 120,
                  child: ProgressLine(line.progress),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _leading(Line line, bool lit) {
    final icon =
        Icon(line.icon, size: 26, color: lit ? Tone.onLit : line.color);
    if (!widget.pictured) return icon;
    return SizedBox(
      width: 48,
      height: 72,
      child: switch (line.picture) {
        null => icon,
        final url => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Image(
              image: KeptImage.wide(
                url,
                (48 * MediaQuery.devicePixelRatioOf(context)).round(),
              ),
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => icon,
            ),
          ),
      },
    );
  }
}
