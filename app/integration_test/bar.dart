import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/ui/layers/band_layer.dart';

/// True while the playback bar is over the picture.
bool barShows(WidgetTester tester) {
  final bar = find.ancestor(
    of: find.byType(BandLayer),
    matching: find.byType(AnimatedOpacity),
  );
  return bar.evaluate().isNotEmpty &&
      tester.widget<AnimatedOpacity>(bar.first).opacity == 1;
}

/// Back, out of the picture: once more when it only hides the bar.
Future<void> leavePicture(
  WidgetTester tester,
  Future<void> Function(LogicalKeyboardKey key) press,
) async {
  if (barShows(tester)) await press(LogicalKeyboardKey.escape);
  await press(LogicalKeyboardKey.escape);
}
