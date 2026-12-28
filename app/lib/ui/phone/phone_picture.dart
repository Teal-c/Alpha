import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../../playback/viewing.dart';
import '../layers/band_tiles.dart';
import '../messages.dart';
import '../options/options_panel.dart';
import '../alpha_theme.dart';
import '../widgets/picture.dart';

/// The picture under a finger. Tap: the buttons. Swipe: another channel, or
/// the whole screen. Twice on a side: back or forward. Long: the options.
class PhonePicture extends StatefulWidget {
  const PhonePicture({
    super.key,
    required this.viewing,
    required this.full,
    required this.controls,
    required this.onTap,
    required this.onZap,
    required this.onFull,
    required this.onOptions,
  });

  final Viewing viewing;

  /// On the whole screen.
  final bool full;

  /// Over the picture; what they leave free is for the gestures.
  final Widget controls;
  final VoidCallback onTap;
  final ValueChanged<int> onZap;
  final ValueChanged<bool> onFull;
  final VoidCallback onOptions;

  @override
  State<PhonePicture> createState() => _PhonePictureState();
}

class _PhonePictureState extends State<PhonePicture> {
  /// From one of these, it is meant.
  static const _far = 60.0;
  static const _fast = 450.0;

  Offset _moved = Offset.zero;
  bool _left = false;

  /// Which way the last double tap went, while it is told.
  int _step = 0;
  Timer? _told;

  Playback get playback => widget.viewing.playback;

  @override
  void dispose() {
    _told?.cancel();
    super.dispose();
  }

  static int _way(double moved, double speed) =>
      moved.abs() < _far && speed.abs() < _fast
          ? 0
          : (moved.abs() < _far ? speed : moved).sign.toInt();

  /// To the left, the next one: like the pages of a book.
  void _onAcross(DragEndDetails end) {
    final way = _way(_moved.dx, end.velocity.pixelsPerSecond.dx);
    if (way != 0) widget.onZap(-way);
  }

  void _onAlong(DragEndDetails end) {
    final way = _way(_moved.dy, end.velocity.pixelsPerSecond.dy);
    if (way != 0 && (way < 0) != widget.full) widget.onFull(way < 0);
  }

  void _onTwice() {
    final way = _left ? -1 : 1;
    widget.viewing.seekBy(widget.viewing.step * way);
    _told?.cancel();
    _told = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _step = 0);
    });
    setState(() => _step = way);
  }

  @override
  Widget build(BuildContext context) {
    final channel = playback.feature == null;
    return GestureDetector(
      // Around the buttons too: these may begin on one of them.
      onLongPress: widget.onOptions,
      onHorizontalDragStart: channel ? (_) => _moved = Offset.zero : null,
      onHorizontalDragUpdate: channel ? (move) => _moved += move.delta : null,
      onHorizontalDragEnd: channel ? _onAcross : null,
      onVerticalDragStart: (_) => _moved = Offset.zero,
      onVerticalDragUpdate: (move) => _moved += move.delta,
      onVerticalDragEnd: _onAlong,
      child: _layers(),
    );
  }

  Widget _layers() => Stack(
      fit: StackFit.expand,
      children: [
        Picture(playback: playback, small: !widget.full),
        LayoutBuilder(
          builder: (_, size) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            // Waiting for a second tap delays the first one.
            onDoubleTapDown: playback.canSeek
                ? (tap) => _left = tap.localPosition.dx < size.maxWidth / 2
                : null,
            onDoubleTap: playback.canSeek ? _onTwice : null,
          ),
        ),
        TooltipTheme(
          data: TooltipTheme.of(context)
              .copyWith(triggerMode: TooltipTriggerMode.manual),
          child: widget.controls,
        ),
        if (_step != 0) _jump(),
      ],
    );

  Widget _jump() => IgnorePointer(
        child: Align(
          alignment: Alignment(_step * 0.72, 0),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Tone.ground.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _step < 0
                      ? Icons.fast_rewind_rounded
                      : Icons.fast_forward_rounded,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  stepName(widget.viewing.step),
                  style: const TextStyle(fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The long press on the picture: tracks, format, volume, sleep.
Future<void> showPictureOptions(
  BuildContext context, {
  required String title,
  required Listenable changes,
  required List<QuickAction> Function() actions,
}) =>
    showOptions(
      context,
      title: title,
      changes: changes,
      options: () => [
        for (final action in actions())
          Option(
            action.icon,
            action.label,
            action.run,
            value: action.value.isEmpty ? null : action.value,
          ),
      ],
    );
