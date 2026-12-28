import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../failure_text.dart';
import '../phone/phone.dart';
import '../alpha_theme.dart';
import 'alpha_loader.dart';

class StatusOverlay extends StatelessWidget {
  const StatusOverlay({
    super.key,
    required this.playback,
    required this.small,
    this.bare = false,
  });

  final Playback playback;
  final bool small;

  /// OK is for the button: it must look chosen, the remote has no other sign.
  final bool bare;

  @override
  Widget build(BuildContext context) =>
      _tell(small: small || Phone.of(context));

  Widget _tell({required bool small}) => switch (playback.status) {
        // Slow to appear: a short wait must not blink.
        PlaybackStatus.playing when playback.buffering && !playback.paused =>
          IgnorePointer(
            child: TweenAnimationBuilder(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInExpo,
              builder: (_, value, child) =>
                  Opacity(opacity: value, child: child),
              child: Center(child: AlphaLoader(size: small ? 56 : 104)),
            ),
          ),
        PlaybackStatus.playing => const SizedBox.shrink(),
        PlaybackStatus.idle => const ColoredBox(color: Tone.ground),
        PlaybackStatus.opening => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AlphaLoader(size: small ? 56 : 104),
                if (playback.replay != null && !small)
                  TweenAnimationBuilder(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: const Duration(seconds: 4),
                    curve: const Interval(.85, 1),
                    builder: (_, value, child) =>
                        Opacity(opacity: value, child: child),
                    child: const Padding(
                      padding: EdgeInsets.only(top: 18),
                      child: Text(
                        'Le serveur prépare le programme',
                        style: TextStyle(fontSize: 17, color: Tone.soft),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        PlaybackStatus.failed => ColoredBox(
            color: Tone.ground,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    playback.feature != null
                        ? 'Cette vidéo ne répond pas'
                        : playback.replay == null
                            ? 'Cette chaîne ne répond pas'
                            : 'Ce programme ne se lance pas',
                    style: TextStyle(fontSize: small ? 15 : 26),
                  ),
                  SizedBox(height: small ? 4 : 8),
                  Text(
                    failureText(
                      code: playback.failure.code,
                      answered: playback.failure.answered,
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: small ? 13 : 18,
                      color: Tone.soft,
                    ),
                  ),
                  if (!small) ...[
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: playback.retry,
                      style: bare
                          ? FilledButton.styleFrom(
                              backgroundColor: Tone.lit,
                              foregroundColor: Tone.onLit,
                            )
                          : null,
                      child: const Text('Réessayer'),
                    ),
                  ],
                ],
              ),
            ),
          ),
      };
}
