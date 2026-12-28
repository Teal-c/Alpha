import 'dart:math';

import 'package:flutter/widgets.dart';

const nameStyle = TextStyle(
  fontSize: 36,
  height: 1.15,
  fontWeight: FontWeight.w700,
);
const storyStyle = TextStyle(fontSize: 18, height: 1.45);

/// The room that [text] takes in [width].
({int lines, double height}) measure(
  BuildContext context,
  String text,
  TextStyle style,
  double width, {
  int? maxLines,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: maxLines,
  )..layout(maxWidth: width);
  final lines = painter.computeLineMetrics().length;
  final height = painter.height;
  painter.dispose();
  return (lines: lines, height: height);
}

/// How many lines of a story fit in [room]: the whole of it when the page is
/// high enough, two at least.
({int lines, bool cut}) fitStory(
  ({int lines, double height}) whole,
  double room,
) {
  final fitting = (room / (whole.height / max(1, whole.lines))).floor();
  final lines = min(whole.lines, max(2, fitting));
  return (lines: lines, cut: lines < whole.lines);
}
