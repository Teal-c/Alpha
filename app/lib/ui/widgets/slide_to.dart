import 'package:flutter/widgets.dart';

extension SlideTo on ScrollController {
  /// Brings [offset] into view. From one end of a long list to the other, the
  /// way is not shown: it would draw every line for nothing.
  void slideTo(double offset, {int milliseconds = 140}) {
    if (!hasClients) return;
    final wanted = offset.clamp(0.0, position.maxScrollExtent);
    final far =
        (wanted - position.pixels).abs() > position.viewportDimension * 2;
    if (far) return jumpTo(wanted);
    animateTo(
      wanted,
      duration: Duration(milliseconds: milliseconds),
      curve: Curves.easeOut,
    );
  }
}
