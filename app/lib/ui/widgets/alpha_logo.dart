import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'logo_paths.dart';
import 'logo_symbol.dart';

/// The letter and the word, as in ressources/logo/alpha.svg.
class AlphaLogo extends StatelessWidget {
  const AlphaLogo({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Alpha',
        image: true,
        child: CustomPaint(
          size: Size(height * logoBox.width / logoBox.height, height),
          painter: _LogoPainter(Tone.accent),
        ),
      );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.accent);

  /// Another one is another drawing.
  final Color accent;

  static final _word = readLogoPath(logoWord);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.height / logoBox.height)
      ..translate(-logoBox.left, -logoBox.top);
    paintSymbol(canvas);
    canvas
      ..translate(logoWordPlace.dx, logoWordPlace.dy)
      ..scale(logoWordScale)
      ..drawPath(_word, logoPen(logoWordStroke, Tone.text));
  }

  @override
  bool shouldRepaint(_LogoPainter before) => before.accent != accent;
}
