import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Tells a short press from a long one, as remote controls do.
class Press {
  LogicalKeyboardKey? _down;
  bool _long = false;

  static bool isOk(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.gameButtonA;

  static bool isBack(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack;

  /// [short] runs when the key is released, [long] once it is held, or again
  /// and again with [repeats].
  KeyEventResult handle(
    KeyEvent event, {
    required VoidCallback short,
    required VoidCallback long,
    bool repeats = false,
  }) {
    final key = event.logicalKey;
    switch (event) {
      case KeyDownEvent():
        _down = key;
        _long = false;
      case KeyRepeatEvent() when _down == key:
        if (!_long || repeats) {
          _long = true;
          long();
        }
      case KeyUpEvent() when _down == key:
        _down = null;
        if (!_long) short();
      default:
        // Pressed before this screen opened: not meant for it.
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }
}
