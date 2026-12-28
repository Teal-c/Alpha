import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../playback/playback.dart';
import 'status_overlay.dart';

class Picture extends StatelessWidget {
  const Picture({
    super.key,
    required this.playback,
    required this.small,
    this.bare = false,
    this.onTap,
    this.onDoubleTap,
  });

  final Playback playback;
  final bool small;

  /// Nothing over the picture: OK is for its own button, if it has one.
  final bool bare;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;

  @override
  Widget build(BuildContext context) {
    final format = small ? PictureFormat.fit : playback.format;
    return GestureDetector(
      onTap: onTap,
      onDoubleTap: small ? null : onDoubleTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Video(
            // Going back to the natural ratio needs a new view.
            key: ValueKey(format),
            controller: playback.video,
            controls: NoVideoControls,
            fill: Colors.black,
            fit: switch (format) {
              PictureFormat.fill => BoxFit.cover,
              PictureFormat.stretch => BoxFit.fill,
              _ => BoxFit.contain,
            },
            aspectRatio: switch (format) {
              PictureFormat.wide => 16 / 9,
              PictureFormat.classic => 4 / 3,
              _ => null,
            },
          ),
          StatusOverlay(playback: playback, small: small, bare: bare),
        ],
      ),
    );
  }
}
