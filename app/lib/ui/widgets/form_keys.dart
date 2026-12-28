import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Fields with the arrows alone: a remote has no Tab key, and a text of one
/// line has no use for Up and Down. OK brings back a closed keyboard.
class FormKeys extends StatelessWidget {
  const FormKeys({super.key, required this.child});

  final Widget child;

  static KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final focus = FocusManager.instance.primaryFocus;
    if (event is KeyUpEvent || focus?.context?.widget is! EditableText &&
        focus?.context?.findAncestorWidgetOfExactType<EditableText>() == null) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        focus!.focusInDirection(TraversalDirection.down);
      case LogicalKeyboardKey.arrowUp:
        focus!.focusInDirection(TraversalDirection.up);
      case LogicalKeyboardKey.select:
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: child,
      );
}
