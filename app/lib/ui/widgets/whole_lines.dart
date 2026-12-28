import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

/// A text in the room there is: whole lines only.
class WholeLines extends StatelessWidget {
  const WholeLines(this.text, {super.key});

  final String text;

  static const _style = TextStyle(fontSize: 16, height: 1.4, color: Tone.soft);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, size) {
          final line = MediaQuery.textScalerOf(context).scale(_style.fontSize!) *
              _style.height!;
          final lines = (size.maxHeight / line).floor();
          return lines < 1
              ? const SizedBox.shrink()
              : Text(
                  text,
                  maxLines: lines,
                  overflow: TextOverflow.ellipsis,
                  style: _style,
                );
        },
      );
}
