import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../messages.dart';
import '../alpha_theme.dart';
import 'kept_image.dart';
import 'pane.dart';
import 'tile_frame.dart';

/// An episode among those of its season: its picture, its number and its name.
/// Without any picture in the season, the words alone. What it is about comes
/// with a long press.
class EpisodeTile extends StatelessWidget {
  const EpisodeTile(
    this.episode, {
    super.key,
    required this.pictured,
    required this.watched,
    required this.lit,
    this.playing = false,
    required this.onTap,
    required this.onOptions,
  });

  static double heightOf(double width, {required bool pictured}) =>
      pictured ? width * 9 / 16 + TileFrame.captionHeight : 66;

  final Episode episode;
  final bool pictured;
  final Watched? watched;
  final bool lit;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  String get _label => '${episode.number}. ${episodeTitle(episode)}';

  String get _detail => [
        if (watched case final watched?)
          watched.finished ? 'Vu' : 'Arrêté à ${elapsed(watched.at)}',
        if (episode.length > Duration.zero) lengthName(episode.length),
      ].join(', ');

  @override
  Widget build(BuildContext context) => pictured
      ? TileFrame(
          label: _label,
          detail: _detail,
          lit: lit,
          marked: playing,
          onTap: onTap,
          onOptions: onOptions,
          picture: EpisodePicture(episode, watched: watched),
        )
      : _words();

  Widget _words() => Semantics(
        button: true,
        selected: lit,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          onLongPress: onOptions,
          onSecondaryTap: onOptions,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: lit ? Tone.lit : Tone.panel.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    color: lit
                        ? Tone.onLit
                        : playing
                            ? Tone.accent
                            : Tone.text,
                  ),
                ),
                if (_detail.isNotEmpty)
                  Text(
                    _detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: lit ? Tone.onLit : Tone.soft,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// The picture of an episode, with how far it was watched.
class EpisodePicture extends StatelessWidget {
  const EpisodePicture(this.episode, {super.key, required this.watched});

  final Episode episode;
  final Watched? watched;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, size) => Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Tone.raised),
            if (episode.picture case final url?)
              Image(
                image: KeptImage.wide(
                  url,
                  (size.maxWidth * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                ),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const _NoPicture(),
              )
            else
              const _NoPicture(),
            if (watched case final watched?)
              watched.finished
                  ? const Positioned(top: 6, right: 6, child: _Seen())
                  : Positioned(
                      left: 8,
                      right: 8,
                      bottom: 8,
                      child: ProgressLine(watched.progress),
                    ),
          ],
        ),
      );
}

class _Seen extends StatelessWidget {
  const _Seen();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: Tone.accent, shape: BoxShape.circle),
        child: Padding(
          padding: EdgeInsets.all(3),
          child: Icon(Icons.check_rounded, size: 16, color: Tone.onAccent),
        ),
      );
}

class _NoPicture extends StatelessWidget {
  const _NoPicture();

  @override
  Widget build(BuildContext context) =>
      const Icon(Icons.movie_outlined, size: 32, color: Tone.soft);
}
