import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../phone/phone.dart';
import '../alpha_theme.dart';
import '../press.dart';
import '../widgets/slide_to.dart';

/// A line of the panel: an action, a value to change, or a title.
class Option {
  const Option(
    this.icon,
    this.label,
    this.run, {
    this.value,
    this.checked,
    this.tint,
    this.stays = false,
  });

  const Option.title(this.label)
      : icon = null,
        run = null,
        value = null,
        checked = null,
        tint = null,
        stays = true;

  final IconData? icon;
  final String label;
  final VoidCallback? run;
  final String? value;
  final bool? checked;

  /// Of the icon, for a colour to choose.
  final Color? tint;

  /// The panel stays open, for a value or for another panel over it.
  final bool stays;
}

/// Slides from the right over the picture, or from the bottom of a phone that
/// stands. The options are asked again at each change, so that values are
/// always the current ones. The list opens on option [start].
Future<void> showOptions(
  BuildContext context, {
  required String title,
  String subtitle = '',
  int subtitleLines = 2,
  required Listenable changes,
  required List<Option> Function() options,
  int start = 0,
}) =>
    showSidePanel(
      context,
      (_) => ListenableBuilder(
        listenable: changes,
        builder: (_, _) => OptionsPanel(
          title: title,
          subtitle: subtitle,
          subtitleLines: subtitleLines,
          options: options,
          start: start,
        ),
      ),
    );

/// The place of a panel, for whatever is in it.
Future<void> showSidePanel(BuildContext context, WidgetBuilder panel) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 180),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(
          begin: _isSheet(context) ? const Offset(0, 1) : const Offset(1, 0),
          end: Offset.zero,
        ).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        ),
        child: child,
      ),
      pageBuilder: (context, _, _) => _isSheet(context)
          ? PhoneSheet(child: panel(context))
          : Align(
              alignment: Alignment.centerRight,
              child: Material(
                color: Tone.panel,
                child: SizedBox(
                  width: 440,
                  height: double.infinity,
                  child: SafeArea(left: false, child: panel(context)),
                ),
              ),
            ),
    );

/// From the bottom, where the thumb is.
bool _isSheet(BuildContext context) =>
    Phone.of(context) && !Phone.isWide(context);

class OptionsPanel extends StatefulWidget {
  const OptionsPanel({
    super.key,
    required this.title,
    required this.subtitle,
    this.subtitleLines = 2,
    required this.options,
    this.start = 0,
  });

  final String title;
  final String subtitle;

  /// More than two for a text to read.
  final int subtitleLines;
  final List<Option> Function() options;
  final int start;

  @override
  State<OptionsPanel> createState() => _OptionsPanelState();
}

class _OptionsPanelState extends State<OptionsPanel> {
  static const _height = 58.0;

  late final _rows = ScrollController(
    initialScrollOffset: max(0, widget.start - 3) * _height,
  );
  late List<Option> _options;
  late int _index = widget.start;

  @override
  void dispose() {
    _rows.dispose();
    super.dispose();
  }

  void _run(Option option) {
    final run = option.run;
    if (run == null) return;
    if (!option.stays) Navigator.of(context).pop();
    run();
    if (option.stays) setState(() {});
  }

  void _move(int step, {bool held = false}) {
    // The titles between the lines are not chosen.
    final lines = [
      for (final (i, option) in _options.indexed)
        if (option.run != null) i,
    ];
    if (lines.isEmpty) return;
    final from = max(0, lines.indexOf(_index));
    setState(
      () => _index = lines[around(from, step, lines.length, held: held)],
    );
    final view = _rows.position.viewportDimension;
    // The titles above the first line come back with it.
    _rows.slideTo(
      _index == lines.first ? 0 : (_index + 0.5) * _height - view / 2,
      milliseconds: 120,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, held: event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, held: event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _move(-8);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _move(8);
    } else if (event is KeyRepeatEvent) {
      // The OK that opened the panel is often still held.
      return KeyEventResult.handled;
    } else if (Press.isOk(key)) {
      if (_options.elementAtOrNull(_index) case final option?) _run(option);
    } else if (Press.isBack(key) || key == LogicalKeyboardKey.arrowLeft) {
      Navigator.of(context).pop();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    _options = widget.options();
    if (_index >= _options.length) _index = 0;
    while (_index < _options.length - 1 && _options[_index].run == null) {
      _index++;
    }
    final phone = Phone.of(context);
    final sheet = _isSheet(context);
    final rows = ListView.builder(
      controller: _rows,
      // As high as its lines, under the thumb.
      shrinkWrap: sheet,
      padding: phone ? const EdgeInsets.only(bottom: 10) : null,
      itemExtent: _height,
      itemCount: _options.length,
      itemBuilder: (_, index) => _row(_options[index], index, phone: phone),
    );
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Column(
        mainAxisSize: sheet ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: phone
                ? EdgeInsets.fromLTRB(28, sheet ? 6 : 20, 28, 10)
                : const EdgeInsets.fromLTRB(28, 32, 28, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: phone ? 20 : 25,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (widget.subtitle.isNotEmpty)
                  Text(
                    widget.subtitle,
                    maxLines: widget.subtitleLines,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: phone ? 15 : 16,
                      color: Tone.soft,
                    ),
                  ),
              ],
            ),
          ),
          sheet ? Flexible(child: rows) : Expanded(child: rows),
        ],
      ),
    );
  }

  /// A finger chooses nothing before touching. Its long values go under the
  /// name, for want of room.
  Widget _row(Option option, int index, {required bool phone}) {
    if (option.run == null) {
      return Container(
        alignment: Alignment.bottomLeft,
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
        child: Text(
          option.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, color: Tone.accent),
        ),
      );
    }
    final lit = index == _index && !phone;
    final under = phone && (option.value?.length ?? 0) > 7;
    final color = lit ? Tone.onLit : Tone.text;
    final icon = switch (option.checked) {
      true => Icons.check_box_rounded,
      false => Icons.check_box_outline_blank_rounded,
      null => option.icon,
    };
    return Semantics(
      button: true,
      checked: option.checked,
      child: InkWell(
        canRequestFocus: false,
        onTap: () {
          _index = index;
          _run(option);
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: lit ? Tone.lit : null,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(icon, size: 24, color: option.tint ?? (lit ? Tone.onLit : Tone.soft)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: phone ? 17 : 18, color: color),
                    ),
                    if (under)
                      Text(
                        option.value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            TextStyle(fontSize: 14, color: Tone.accent),
                      ),
                  ],
                ),
              ),
              if (option.value case final value? when !under)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 16,
                      color: lit ? Tone.onLit : Tone.accent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
