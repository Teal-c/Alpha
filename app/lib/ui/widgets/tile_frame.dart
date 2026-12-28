import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

/// A picture and what is under it: a title, a channel. The chosen one is
/// larger, with a light edge.
class TileFrame extends StatelessWidget {
  const TileFrame({
    super.key,
    required this.label,
    required this.detail,
    required this.lit,
    required this.onTap,
    required this.picture,
    this.onOptions,
    this.marked = false,
  });

  /// Room under the picture for the two lines.
  static const captionHeight = 50.0;

  final String label;
  final String detail;
  final bool lit;

  /// What is being watched.
  final bool marked;
  final VoidCallback onTap;
  final VoidCallback? onOptions;
  final Widget picture;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          onLongPress: onOptions,
          onSecondaryTap: onOptions,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedScale(
                  scale: lit ? 1.05 : 1,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border:
                          lit ? Border.all(color: Tone.lit, width: 4) : null,
                    ),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: picture,
                  ),
                ),
              ),
              SizedBox(
                height: captionHeight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: lit ? FontWeight.w700 : FontWeight.w500,
                          color: marked ? Tone.accent : Tone.text,
                        ),
                      ),
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: Tone.soft),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
