import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'alpha_loader.dart';

/// In the middle of the room left for the episodes: a wait that cannot be
/// missed, or why there is nothing.
class TitleWait extends StatelessWidget {
  const TitleWait(this.text, {super.key, required this.waiting});

  final String text;
  final bool waiting;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (waiting) ...[
              const AlphaLoader(size: 96),
              const SizedBox(height: 24),
            ],
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      );
}

/// A button on the page of a title. In a column, it takes its [width] and its
/// label shrinks to fit.
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.icon,
    required this.lit,
    this.opens = false,
    this.width,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool lit;

  /// It shows a list to choose from.
  final bool opens;
  final double? width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = lit ? Tone.onLit : Tone.text;
    return Semantics(
      button: true,
      child: InkWell(
        canRequestFocus: false,
        onTap: onTap,
        child: Container(
          width: width,
          height: 44,
          padding: EdgeInsets.symmetric(horizontal: width == null ? 18 : 12),
          decoration: BoxDecoration(
            color: lit ? Tone.lit : Tone.raised,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 17, color: color),
                  ),
                ),
              ),
              if (opens) ...[
                const SizedBox(width: 6),
                Icon(Icons.expand_more_rounded, size: 24, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
