import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/around.dart';
import '../core/profiles.dart';
import 'phone/phone.dart';
import 'press.dart';
import 'alpha_theme.dart';

/// True once the code of [profile] is typed. [reason] says why it is needed.
Future<bool> askCode(
  BuildContext context,
  Profiles profiles,
  Profile profile,
  Uri server, {
  required String reason,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => CodePad(
        title: 'Code de ${profile.name}',
        help: '$reason Oublié ? Il se change sur ${server.authority}, page Profils.',
        onTyped: (code) {
          if (profiles.opens(profile, code)) {
            Navigator.of(context).pop(true);
            return null;
          }
          final rest = profiles.rest;
          return rest == null
              ? 'Ce n’est pas ce code.'
              : 'Trop d’essais. Attendez ${rest.inSeconds + 1} secondes.';
        },
      ),
    ) ??
    false;

/// A new code, typed twice. Null when the person gives up.
Future<String?> chooseCode(BuildContext context) {
  String? first;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, redraw) => CodePad(
        title: first == null ? 'Choisissez un code' : 'Retapez le code',
        help: 'Vous direz ensuite quand il est demandé.',
        onTyped: (code) {
          if (first == null) {
            redraw(() => first = code);
            return '';
          }
          if (code == first) {
            Navigator.of(context).pop(code);
            return null;
          }
          redraw(() => first = null);
          return 'Les deux codes sont différents. Recommencez.';
        },
      ),
    ),
  );
}

/// Four digits, with the arrows of a remote, its digits or the mouse.
class CodePad extends StatefulWidget {
  const CodePad({
    super.key,
    required this.title,
    required this.help,
    required this.onTyped,
  });

  final String title;
  final String help;

  /// Null when it is over, or what to say before typing again.
  final String? Function(String code) onTyped;

  @override
  State<CodePad> createState() => _CodePadState();
}

class _CodePadState extends State<CodePad> {
  static const _length = 4;
  static const _close = 'close', _erase = 'erase';
  static const _pad = [
    '1', '2', '3', //
    '4', '5', '6', //
    '7', '8', '9', //
    _close, '0', _erase,
  ];

  String _typed = '';
  String _said = '';
  int _index = 0;

  void _press(String key) {
    if (key == _close) return Navigator.of(context).pop();
    if (key == _erase) {
      if (_typed.isEmpty) return;
      return setState(() => _typed = _typed.substring(0, _typed.length - 1));
    }
    setState(() {
      _typed += key;
      _said = '';
    });
    if (_typed.length < _length) return;
    final said = widget.onTyped(_typed);
    if (said == null) return;
    setState(() {
      _typed = '';
      _said = said;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final held = event is KeyRepeatEvent;
    final (row, column) = (_index ~/ 3, _index % 3);
    final next = switch (key) {
      LogicalKeyboardKey.arrowLeft =>
        row * 3 + around(column, -1, 3, held: held),
      LogicalKeyboardKey.arrowRight =>
        row * 3 + around(column, 1, 3, held: held),
      LogicalKeyboardKey.arrowUp => around(row, -1, 4, held: held) * 3 + column,
      LogicalKeyboardKey.arrowDown =>
        around(row, 1, 4, held: held) * 3 + column,
      _ => null,
    };
    if (next != null) {
      setState(() => _index = next);
    } else if (held) {
      // The OK that opened the pad is often still held.
    } else if (Press.isOk(key)) {
      _press(_pad[_index]);
    } else if (Press.isBack(key)) {
      _press(_close);
    } else if (key == LogicalKeyboardKey.backspace) {
      _press(_erase);
    } else if (int.tryParse(event.character ?? '') case final digit?) {
      _press('$digit');
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Tone.panel,
        child: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 26, 32, 22),
            child: SizedBox(
              width: 300,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _dots(),
                  Container(
                    height: 44,
                    alignment: Alignment.center,
                    child: Text(
                      _said,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 15, color: Tone.wrong),
                    ),
                  ),
                  Wrap(
                    spacing: 9,
                    runSpacing: 9,
                    children: [
                      for (final (index, key) in _pad.indexed) _key(index, key),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.help,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15, color: Tone.soft),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _dots() => Semantics(
        label: '${_typed.length} chiffres sur $_length',
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _length; i++)
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _typed.length ? Tone.accent : Tone.line,
                ),
              ),
          ],
        ),
      );

  Widget _key(int index, String key) {
    final lit = index == _index && !Phone.of(context);
    final color = lit ? Tone.onLit : Tone.text;
    return Material(
      color: lit ? Tone.lit : Tone.raised,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        canRequestFocus: false,
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          _index = index;
          _press(key);
        },
        child: SizedBox(
          width: 94,
          height: 54,
          child: Center(
            child: switch (key) {
              _close => Icon(
                  Icons.close_rounded,
                  color: color,
                  semanticLabel: 'Annuler',
                ),
              _erase => Icon(
                  Icons.backspace_outlined,
                  color: color,
                  size: 22,
                  semanticLabel: 'Effacer',
                ),
              _ => Text(key, style: TextStyle(fontSize: 24, color: color)),
            },
          ),
        ),
      ),
    );
  }
}
