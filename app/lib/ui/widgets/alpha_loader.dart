import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'logo_paths.dart';
import 'logo_symbol.dart';

/// A wait: a light runs along the letter.
class AlphaLoader extends StatefulWidget {
  const AlphaLoader({super.key, this.size = 104});

  final double size;

  @override
  State<AlphaLoader> createState() => _AlphaLoaderState();
}

class _AlphaLoaderState extends State<AlphaLoader>
    with SingleTickerProviderStateMixin {
  late final _run = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _run.stop();
    } else if (!_run.isAnimating) {
      _run.repeat();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Chargement',
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.square(widget.size),
            painter: _LoaderPainter(
              _run,
              still: MediaQuery.disableAnimationsOf(context),
              accent: Tone.accent,
            ),
          ),
        ),
      );
}

class _LoaderPainter extends CustomPainter {
  _LoaderPainter(this.run, {required this.still, required this.accent})
      : super(repaint: run);

  final Animation<double> run;
  final bool still;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    // The letter is white: it must show over a bright picture too.
    canvas
      ..drawCircle(
        centre,
        radius * 1.5,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Tone.ground.withValues(alpha: .6),
              Tone.ground.withValues(alpha: 0),
            ],
            stops: const [.45, 1],
          ).createShader(Rect.fromCircle(center: centre, radius: radius * 1.5)),
      )
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(radius / logoReach);
    paintSymbol(canvas, run: still ? null : run.value);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoaderPainter before) =>
      before.run != run ||
      before.still != still ||
      before.accent != accent;
}
