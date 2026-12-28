import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';

/// The rating of a title, apart from its other facts. [from] says who gives
/// it: the source of the person, which does not tell where it takes it.
class RatingTag extends StatelessWidget {
  const RatingTag(this.rating, {super.key, this.from});

  final double rating;
  final String? from;

  @override
  Widget build(BuildContext context) {
    final from = this.from;
    final size = from == null ? 13.0 : 17.0;
    final value = rating.toStringAsFixed(1).replaceFirst('.', ',');
    return Semantics(
      label: 'Note : $value sur 10${from == null ? '' : ', selon $from'}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: size * 0.6,
          vertical: size * 0.22,
        ),
        decoration: BoxDecoration(
          color: Tone.raised.withValues(alpha: from == null ? 0.92 : 1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: size * 1.2, color: Tone.accent),
            SizedBox(width: size * 0.3),
            Text(
              from == null ? value : '$value/10',
              style: TextStyle(
                fontSize: size,
                fontWeight: FontWeight.w700,
                color: Tone.text,
              ),
            ),
            if (from != null)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(
                  '  selon $from',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: size - 1, color: Tone.soft),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
