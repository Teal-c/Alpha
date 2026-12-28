import 'package:material_ui/material_ui.dart';

import '../../core/models/programme.dart';
import '../../playback/viewing.dart';
import '../alpha_theme.dart';
import '../messages.dart';
import '../widgets/seek_bar.dart';

/// Where the playback is, live, in a replay or in a video.
class _Place extends StatelessWidget {
  const _Place(this.viewing, this.shown, this.now, this.builder);

  final Viewing viewing;
  final Programme? shown;
  final DateTime now;
  final Widget Function(Duration at, Duration length) builder;

  @override
  Widget build(BuildContext context) {
    final playback = viewing.playback;
    if (shown case final shown? when playback.replay == null) {
      return builder(now.difference(shown.start), shown.length);
    }
    return ValueListenableBuilder(
      valueListenable: playback.position,
      builder: (_, position, _) => builder(position, playback.length),
    );
  }
}

class BandProgress extends StatelessWidget {
  const BandProgress({
    super.key,
    required this.viewing,
    required this.shown,
    required this.now,
    required this.lit,
    this.reach = 22,
  });

  final Viewing viewing;

  /// The programme on air or being replayed.
  final Programme? shown;
  final DateTime now;

  /// Under the arrows.
  final bool lit;

  /// See [SeekBar.reach].
  final double reach;

  @override
  Widget build(BuildContext context) => _Place(
        viewing,
        shown,
        now,
        (at, length) => SeekBar(
          at: at,
          length: length,
          lit: lit,
          reach: reach,
          reachable: shown != null && shown!.isOnAirAt(now)
              ? now.difference(shown!.start)
              : null,
          onSeek: viewing.canSeek ? viewing.seekTo : null,
        ),
      );
}

/// "04:49 / 20:00", beside the playback buttons.
class BandTime extends StatelessWidget {
  const BandTime({
    super.key,
    required this.viewing,
    required this.shown,
    required this.now,
    this.size = 17,
  });

  final Viewing viewing;
  final Programme? shown;
  final DateTime now;
  final double size;

  @override
  Widget build(BuildContext context) => _Place(
        viewing,
        shown,
        now,
        (at, length) => length == Duration.zero
            ? const SizedBox.shrink()
            : Text.rich(
                TextSpan(
                  text: elapsed(at),
                  children: [
                    TextSpan(
                      text: ' / ${elapsed(length)}',
                      style: const TextStyle(color: Tone.soft),
                    ),
                  ],
                ),
                maxLines: 1,
                style: TextStyle(fontSize: size),
              ),
      );
}
