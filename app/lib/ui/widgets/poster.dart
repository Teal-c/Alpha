import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../alpha_theme.dart';
import 'kept_image.dart';
import 'pane.dart';
import 'rating_tag.dart';
import 'tile_frame.dart';

/// The picture of a title, or its name when there is none.
class PosterImage extends StatelessWidget {
  const PosterImage(this.title, {super.key, required this.width});

  final VideoTitle title;
  final double width;

  @override
  Widget build(BuildContext context) {
    final name = Container(
      color: Tone.raised,
      padding: EdgeInsets.all(width * 0.08),
      alignment: Alignment.center,
      child: Text(
        title.name,
        maxLines: 4,
        textAlign: TextAlign.center,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: width * 0.1, color: Tone.accent),
      ),
    );
    final url = title.poster;
    if (url == null) return name;
    return Image(
      image: KeptImage.wide(
        url,
        (width * MediaQuery.devicePixelRatioOf(context)).round(),
      ),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => name,
      frameBuilder: (_, child, frame, _) =>
          frame == null ? const ColoredBox(color: Tone.raised) : child,
    );
  }
}

class PosterTile extends StatelessWidget {
  const PosterTile(
    this.title, {
    super.key,
    required this.width,
    required this.lit,
    required this.progress,
    required this.listed,
    required this.onTap,
    this.onOptions,
  });

  /// With its caption, for a tile [width] wide.
  static double heightOf(double width) =>
      width * 1.5 + TileFrame.captionHeight;

  final VideoTitle title;
  final double width;
  final bool lit;
  final double progress;
  final bool listed;
  final VoidCallback onTap;
  final VoidCallback? onOptions;

  @override
  Widget build(BuildContext context) => TileFrame(
        label: title.name,
        detail: title.year,
        lit: lit,
        onTap: onTap,
        onOptions: onOptions,
        picture: Stack(
          fit: StackFit.expand,
          children: [
            PosterImage(title, width: width),
            if (title.rating > 0)
              Positioned(top: 8, left: 8, child: RatingTag(title.rating)),
            if (listed)
              Positioned(
                top: 8,
                right: 8,
                child: Icon(
                  Icons.bookmark_rounded,
                  color: Tone.accent,
                  shadows: [Shadow(blurRadius: 8)],
                ),
              ),
            if (progress > 0)
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: ProgressLine(progress),
              ),
          ],
        ),
      );
}

/// A title in the results of the search.
class TitleRow extends StatelessWidget {
  const TitleRow(
    this.title, {
    super.key,
    this.source,
    required this.lit,
    required this.onTap,
    required this.onOptions,
    this.over = false,
  });

  final VideoTitle title;

  /// Told when there are several.
  final String? source;
  final bool lit;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  /// The picture shows through.
  final bool over;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          onLongPress: onOptions,
          onSecondaryTap: onOptions,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: lit
                  ? Tone.lit
                  : Tone.panel.withValues(alpha: over ? 0.8 : 1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  height: double.infinity,
                  child: PosterImage(title, width: 44),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: lit ? Tone.onLit : Tone.text,
                        ),
                      ),
                      Text(
                        [
                          title.kind == TitleKind.film ? 'Film' : 'Série',
                          if (title.year.isNotEmpty) title.year,
                          ?source,
                        ].join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          color: lit ? Tone.onLit : Tone.soft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}
