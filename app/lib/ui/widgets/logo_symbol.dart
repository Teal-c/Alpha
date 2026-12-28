import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'logo_paths.dart';

final _letter = readLogoPath(logoLetter);
final _play = readLogoPath(logoPlay);
final ui.PathMetric _line = _letter.computeMetrics().single;

/// The letter around the origin. With [run], from 0 to 1, a light goes along
/// its stroke: something is on its way.
void paintSymbol(Canvas canvas, {double? run}) {
  canvas.drawPath(
    _letter,
    logoPen(logoStroke, run == null ? Tone.text : Tone.text.withValues(alpha: .28)),
  );
  if (run != null) {
    final end = run * (1 + _light), start = end - _light;
    final lit = _line.extractPath(
      start.clamp(0, 1) * _line.length,
      end.clamp(0, 1) * _line.length,
    );
    canvas.drawPath(lit, logoPen(logoStroke, Tone.text));
  }
  canvas
    ..drawPath(_play, Paint()..color = Tone.accent)
    ..drawPath(_play, logoPen(8, Tone.accent));
}

/// The part of the stroke that is lit.
const _light = .45;

Paint logoPen(double width, Color color) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..color = color;

/// The few commands that the drawing uses, all from the origin.
Path readLogoPath(String data) {
  final path = Path();
  for (final part in RegExp('([MLCAZ])([^MLCAZ]*)').allMatches(data)) {
    final n = [
      for (final number in RegExp(r'-?[\d.]+').allMatches(part[2]!))
        double.parse(number[0]!),
    ];
    switch (part[1]) {
      case 'M':
        path.moveTo(n[0], n[1]);
      case 'L':
        path.lineTo(n[0], n[1]);
      case 'C':
        path.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      case 'A':
        path.arcToPoint(
          Offset(n[5], n[6]),
          radius: Radius.elliptical(n[0], n[1]),
          largeArc: n[3] == 1,
          clockwise: n[4] == 1,
        );
      case 'Z':
        path.close();
    }
  }
  return path;
}
