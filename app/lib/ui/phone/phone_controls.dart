import 'package:material_ui/material_ui.dart';

import '../../core/models/programme.dart';
import '../../playback/playback.dart';
import '../../playback/viewing.dart';
import '../layers/band_progress.dart';
import '../layers/transport_row.dart';
import '../messages.dart';
import '../alpha_theme.dart';
import '../transport.dart';
import 'phone_head.dart';

/// The buttons over the picture of a phone, for a few seconds.
class PhoneControls extends StatelessWidget {
  const PhoneControls({
    super.key,
    required this.viewing,
    required this.transport,
    required this.now,
    required this.visible,
    required this.full,
    required this.onTouched,
    required this.onFull,
    required this.onStop,
    required this.onOptions,
    required this.onChannels,
  });

  final Viewing viewing;
  final Transport transport;
  final DateTime now;
  final bool visible;
  final bool full;

  /// They stay a little longer.
  final VoidCallback onTouched;
  final ValueChanged<bool> onFull;
  final VoidCallback onStop;
  final VoidCallback onOptions;

  /// The list of the channels, over the whole picture.
  final VoidCallback onChannels;

  Playback get playback => viewing.playback;

  @override
  Widget build(BuildContext context) {
    final item = playback.current;
    final shown = playback.feature != null || item == null
        ? null
        : playback.replay ?? viewing.library.onAir(item, now);
    final failed = playback.status == PlaybackStatus.failed;
    return IgnorePointer(
      ignoring: !visible && !failed,
      child: ExcludeSemantics(
        excluding: !visible && !failed,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: slideTime,
              child: Listener(
                onPointerDown: (_) => onTouched(),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const IgnorePointer(child: _Shade()),
                    SafeArea(
                      top: full,
                      bottom: full,
                      left: full,
                      right: full,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: full ? 14 : 4,
                          vertical: full ? 8 : 0,
                        ),
                        child: Column(
                          children: [
                            _top(shown),
                            const Spacer(),
                            _bottom(shown),
                          ],
                        ),
                      ),
                    ),
                    if (playback.status == PlaybackStatus.playing) _moving(),
                  ],
                ),
              ),
            ),
            if (failed)
              Align(
                alignment: const Alignment(0, 0.62),
                child: FilledButton(
                  onPressed: playback.retry,
                  child: const Text('Réessayer'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _top(Programme? shown) {
    final item = playback.current;
    final feature = playback.feature;
    final name = feature?.title.name ?? shown?.title ?? item?.name ?? '';
    final under = feature != null
        ? switch (feature.episode) {
            final episode? => episodeName(episode),
            null => '',
          }
        : shown == null
            ? ''
            : '${item?.name}, ${timeRange(shown)}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (full)
          PhoneIcon(
            Icons.arrow_back_rounded,
            'Quitter le plein écran',
            () => onFull(false),
          )
        else
          const SizedBox(width: 12),
        Expanded(
          child: IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(top: full ? 4 : 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: full ? 19 : 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (under.isNotEmpty)
                    Text(
                      under,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (full && feature == null)
          PhoneIcon(Icons.format_list_bulleted_rounded, 'Chaînes', onChannels),
        PhoneIcon(Icons.tune_rounded, 'Options', onOptions, size: 23),
        PhoneIcon(Icons.close_rounded, 'Arrêter', onStop),
      ],
    );
  }

  Widget _moving() => Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (index, button)
                in transport.buttons.take(transport.split).indexed)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: full ? 10 : 3),
                child: _button(button, main: index == transport.mainIndex),
              ),
          ],
        ),
      );

  /// While it loads, the logo turns in the place of the main one.
  Widget _button(TransportButton button, {required bool main}) =>
      Visibility.maintain(
        visible: !main || !playback.buffering || playback.paused,
        child: IconButton(
          tooltip: button.label,
          onPressed: button.run,
          iconSize: (main ? 44 : 30) + (full ? 8 : 0),
          color: Tone.text,
          disabledColor: Tone.text.withValues(alpha: 0.28),
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
          icon: Icon(button.icon),
        ),
      );

  Widget _bottom(Programme? shown) {
    final timed = shown != null || playback.feature != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const SizedBox(width: 12),
            Expanded(
              child: timed
                  ? BandTime(viewing: viewing, shown: shown, now: now, size: 14)
                  : const SizedBox.shrink(),
            ),
            for (final button in transport.buttons.skip(transport.split))
              if (button.run != null)
                PhoneIcon(button.icon, button.label, button.run, size: 23),
            PhoneIcon(
              full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
              full ? 'Quitter le plein écran' : 'Plein écran',
              () => onFull(!full),
              size: 28,
            ),
          ],
        ),
        if (timed)
          Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, full ? 4 : 0),
            child: BandProgress(
              viewing: viewing,
              shown: shown,
              now: now,
              lit: false,
              reach: 26,
            ),
          ),
      ],
    );
  }
}

/// White stays readable on any picture.
class _Shade extends StatelessWidget {
  const _Shade();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.35, 0.6, 1],
            colors: [
              Color(0xCC000000),
              Color(0x66000000),
              Color(0x66000000),
              Color(0xCC000000),
            ],
          ),
        ),
      );
}
