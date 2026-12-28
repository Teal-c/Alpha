import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

/// A column that slides in and out beside the others, without being squeezed.
class SlidingPane extends StatelessWidget {
  const SlidingPane({
    super.key,
    required this.shown,
    required this.width,
    required this.child,
    this.from = Alignment.centerRight,
  });

  final bool shown;
  final double width;
  final Widget child;

  /// The side that stays in sight while the column opens.
  final Alignment from;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        excluding: !shown,
        child: AnimatedContainer(
          duration: slideTime,
          curve: slideCurve,
          width: shown ? width : 0,
          child: ClipRect(
            child: OverflowBox(
              alignment: from,
              minWidth: width,
              maxWidth: width,
              child: child,
            ),
          ),
        ),
      );
}
