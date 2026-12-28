import 'package:flutter/widgets.dart';

import '../phone/phone.dart';

/// Draws the interface for a screen of 680 points and shrinks it to a smaller
/// one: a television says 540. The one of a phone is drawn at its size.
class DesignScale extends StatefulWidget {
  const DesignScale({super.key, required this.child});

  final Widget child;

  @override
  State<DesignScale> createState() => _DesignScaleState();
}

class _DesignScaleState extends State<DesignScale> {
  static const _height = 680.0;

  /// A smaller screen that is not a phone: read from closer.
  static const _lowHeight = 480.0;
  static const _television = 500.0;

  /// The keyboard of a television covers the bottom without telling its size.
  static const _hiddenKeyboard = 0.46;

  bool _typing = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    final typing = FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    if (typing != _typing) setState(() => _typing = typing);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final real = media.size;
    final phone = Phone.of(context);
    final television = !phone && real.height >= _television;
    final wanted = phone
        ? real.height
        : television
            ? _height
            : _lowHeight;
    if (real.isEmpty) return widget.child;
    final zoom = real.height < wanted ? real.height / wanted : 1.0;
    final drawn = real / zoom;
    var insets = media.viewInsets / zoom;
    if (television && _typing && insets.bottom == 0) {
      insets = insets.copyWith(bottom: drawn.height * _hiddenKeyboard);
    }
    return FittedBox(
      child: SizedBox.fromSize(
        size: drawn,
        child: MediaQuery(
          data: media.copyWith(
            size: drawn,
            devicePixelRatio: media.devicePixelRatio * zoom,
            padding: media.padding / zoom,
            viewPadding: media.viewPadding / zoom,
            viewInsets: insets,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
