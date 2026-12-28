import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import '../messages.dart';

/// Where we are in what plays. A click or a drag goes elsewhere.
class SeekBar extends StatefulWidget {
  const SeekBar({
    super.key,
    required this.at,
    required this.length,
    this.lit = false,
    this.reach = 22,
    this.reachable,
    this.onSeek,
  });

  final Duration at;
  final Duration length;

  /// Under the arrows: larger.
  final bool lit;

  /// How high the bar answers, around its line: more for a finger.
  final double reach;

  /// What can be reached, when the programme is still on air.
  final Duration? reachable;
  final ValueChanged<Duration>? onSeek;

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double get _height => widget.reach;

  /// Position of the mouse on the bar, from 0 to 1.
  double? _mouse;
  double? _drag;

  double _share(Duration time) => widget.length == Duration.zero
      ? 0
      : (time.inSeconds / widget.length.inSeconds).clamp(0, 1);

  double get _most => _share(widget.reachable ?? widget.length);

  void _release() {
    if (_drag case final share?) {
      widget.onSeek?.call(widget.length * share);
      setState(() => _drag = null);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, size) {
          final width = size.maxWidth;
          final active = widget.onSeek != null;
          final share = _drag ?? _share(widget.at);
          final shown = _drag ?? _mouse;
          final thick = widget.lit ? 9.0 : 5.0;
          final round = widget.lit ? 22.0 : 14.0;
          double at(Offset point) => (point.dx / width).clamp(0, _most);
          Widget line(double part, Color color) => Positioned(
                left: 0,
                top: (_height - thick) / 2,
                width: width * part,
                height: thick,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(thick / 2),
                  ),
                ),
              );
          return MouseRegion(
            cursor: active ? SystemMouseCursors.click : MouseCursor.defer,
            onHover: active
                ? (event) => setState(() => _mouse = at(event.localPosition))
                : null,
            onExit: (_) => setState(() => _mouse = null),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: active
                  ? (event) =>
                      widget.onSeek!(widget.length * at(event.localPosition))
                  : null,
              onHorizontalDragUpdate: active
                  ? (event) => setState(() => _drag = at(event.localPosition))
                  : null,
              onHorizontalDragEnd: active ? (_) => _release() : null,
              child: SizedBox(
                height: _height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    line(1, Tone.text.withValues(alpha: 0.18)),
                    if (widget.reachable != null)
                      line(_most, Tone.text.withValues(alpha: 0.3)),
                    line(share, Tone.accent),
                    Positioned(
                      left: width * share - round / 2,
                      top: (_height - round) / 2,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: widget.lit ? Tone.lit : Tone.text,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(dimension: round),
                      ),
                    ),
                    if (shown != null)
                      Positioned(
                        left: (width * shown - 40).clamp(0, width - 80),
                        bottom: _height + 2,
                        width: 80,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Tone.raised,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Text(
                              elapsed(widget.length * shown),
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 15),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      );
}
