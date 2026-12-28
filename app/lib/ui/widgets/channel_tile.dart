import 'package:material_ui/material_ui.dart';

import '../../core/library.dart';
import '../../core/models/programme.dart';
import '../alpha_theme.dart';
import 'channel_logo.dart';
import 'pane.dart';
import 'tile_frame.dart';

/// The logo of a channel, with what it shows now under it.
class ChannelTile extends StatelessWidget {
  const ChannelTile(
    this.item, {
    super.key,
    required this.programme,
    required this.now,
    required this.lit,
    required this.playing,
    required this.favourite,
    required this.onTap,
    required this.onOptions,
  });

  /// With its caption, for a tile [width] wide.
  static double heightOf(double width) =>
      width * 9 / 16 + TileFrame.captionHeight;

  final LibraryChannel item;
  final Programme? programme;
  final DateTime now;
  final bool lit;

  /// The channel on the picture.
  final bool playing;
  final bool favourite;
  final VoidCallback onTap;
  final VoidCallback onOptions;

  @override
  Widget build(BuildContext context) => TileFrame(
        label: item.name,
        detail: programme?.title ?? '',
        lit: lit,
        marked: playing,
        onTap: onTap,
        onOptions: onOptions,
        picture: ColoredBox(
          color: Tone.raised,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                // The bar of the programme is under it.
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                child: ChannelLogo(item, letter: 48),
              ),
              if (playing)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Icon(
                    Icons.play_arrow_rounded,
                    size: 20,
                    color: Tone.accent,
                  ),
                ),
              if (favourite)
                const Positioned(
                  top: 8,
                  right: 8,
                  child:
                      Icon(Icons.star_rounded, size: 18, color: Tone.soft),
                ),
              if (programme case final programme?)
                Positioned(
                  left: 10,
                  right: 10,
                  bottom: 9,
                  child: ProgressLine(programme.progressAt(now), height: 3),
                ),
            ],
          ),
        ),
      );
}
