import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/android_device.dart';
import '../alpha_theme.dart';

/// Tells the pages below that they are drawn for a phone.
class Phone extends InheritedWidget {
  const Phone({
    super.key,
    required this.here,
    required this.wide,
    required super.child,
  });

  final bool here;

  /// Lying on its side.
  final bool wide;

  static Phone? _in(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Phone>();

  static bool of(BuildContext context) => _in(context)?.here ?? false;

  static bool isWide(BuildContext context) => _in(context)?.wide ?? false;

  @override
  bool updateShouldNotify(Phone old) => here != old.here || wide != old.wide;
}

/// Knows a phone by its size, and gives it its bars: seen when it stands,
/// away when it lies.
class PhoneScope extends StatefulWidget {
  const PhoneScope({super.key, required this.touch, required this.child});

  final bool touch;
  final Widget child;

  @override
  State<PhoneScope> createState() => _PhoneScopeState();
}

class _PhoneScopeState extends State<PhoneScope> {
  /// In its smaller direction, a television says 540 and a tablet 600.
  /// The same limit as in Turning.kt, where the virtual television may also
  /// play the part of a phone.
  static const _limit =
      bool.fromEnvironment('ALPHA_TELEPHONE') ? 600.0 : 500.0;

  static const _bars = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarIconBrightness: Brightness.light,
  );

  bool _here = false;
  bool _wide = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    final before = _here && !_wide;
    _here = widget.touch && !size.isEmpty && size.shortestSide < _limit;
    _wide = _here && size.width > size.height;
    final stands = _here && !_wide;
    if (stands == before || !Platform.isAndroid) return;
    unawaited(SystemChrome.setEnabledSystemUIMode(
      stands ? SystemUiMode.edgeToEdge : SystemUiMode.immersiveSticky,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion(
      value: _bars,
      child: Phone(
        here: _here,
        wide: _wide,
        child: Theme(
          data: _here
              ? theme.copyWith(
                  dialogTheme: theme.dialogTheme.copyWith(
                    insetPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 24,
                    ),
                  ),
                )
              : theme,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Turns the screen, until the phone is held that way. Null: as it is held.
Future<void> turn({required bool? lying}) async {
  if (Platform.isAndroid) {
    await androidChannel.invokeMethod<void>('turn', lying);
  }
}

/// Behind the other applications, without closing.
Future<void> goToBackground() async {
  if (Platform.isAndroid) {
    await androidChannel.invokeMethod<void>('background');
  }
}

/// A panel from the bottom of a phone that stands. Pulled down, it closes.
class PhoneSheet extends StatefulWidget {
  const PhoneSheet({super.key, required this.child});

  final Widget child;

  @override
  State<PhoneSheet> createState() => _PhoneSheetState();
}

class _PhoneSheetState extends State<PhoneSheet> {
  double _pulled = 0;

  void _release(DragEndDetails end) {
    if (_pulled > 90 || (end.primaryVelocity ?? 0) > 700) {
      Navigator.of(context).pop();
    } else {
      setState(() => _pulled = 0);
    }
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.bottomCenter,
        child: Transform.translate(
          offset: Offset(0, _pulled),
          child: Material(
            color: Tone.panel,
            clipBehavior: Clip.antiAlias,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.76,
                ),
                child: GestureDetector(
                  onVerticalDragUpdate: (move) => setState(
                    () => _pulled = max(0, _pulled + move.delta.dy),
                  ),
                  onVerticalDragEnd: _release,
                  onVerticalDragCancel: () => setState(() => _pulled = 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 4,
                        margin: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: Tone.line,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Flexible(child: widget.child),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
