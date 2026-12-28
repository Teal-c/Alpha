import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

class ProgressLine extends StatelessWidget {
  const ProgressLine(
    this.value, {
    super.key,
    this.height = 4,
    this.color,
  });

  final double value;
  final double height;

  /// That of the profile when nothing says it.
  final Color? color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
        value: value,
        minHeight: height,
        color: color ?? Tone.accent,
        backgroundColor: Tone.text.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(height / 2),
      );
}

/// A small label: "Replay", "FHD", "Pause"…
class PaneTag extends StatelessWidget {
  const PaneTag(this.label, {super.key, this.color = Tone.soft});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Tone.over(color),
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

/// Back, for the mouse: the same place and the same look on every page.
class BackArrow extends StatelessWidget {
  const BackArrow({super.key, required this.onTap, this.label = 'Retour'});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          iconSize: 26,
          style: IconButton.styleFrom(
            foregroundColor: Tone.text,
            backgroundColor: Tone.ground.withValues(alpha: 0.55),
          ),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      );
}
