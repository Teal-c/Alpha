import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The Back key of Android, answered once: by the page in front, or here.
///
/// Left to itself, Android goes back a second time when the key is released,
/// on whatever the first press has just uncovered.
class BackKey extends StatefulWidget {
  const BackKey({super.key, required this.navigator, required this.child});

  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  @override
  State<BackKey> createState() => _BackKeyState();
}

class _BackKeyState extends State<BackKey> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_keep);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keep);
    super.dispose();
  }

  /// Handled, whatever the pages answer: Android never sees it again.
  static bool _keep(KeyEvent event) =>
      event.logicalKey == LogicalKeyboardKey.goBack;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_keep(event)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) _back();
    return KeyEventResult.handled;
  }

  Future<void> _back() async {
    final gone = await widget.navigator.currentState?.maybePop() ?? false;
    if (!gone) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) => Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: widget.child,
      );
}
