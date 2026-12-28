import 'package:material_ui/material_ui.dart';

import 'episode_tile.dart';

/// How the episodes of a season are laid out in a given width.
class EpisodeGrid {
  EpisodeGrid(double room, {required this._pictured, double wanted = 180})
      : columns = ((room - around * 2 + gap) / (wanted + gap)).floor().clamp(
              2,
              8,
            ),
        _room = room;

  static const gap = 16.0;

  /// The chosen tile is larger than its place.
  static const around = 6.0;

  final int columns;
  final double _room;
  final bool _pictured;

  double get _width => (_room - around * 2 - gap * (columns - 1)) / columns;
  double get tileHeight =>
      EpisodeTile.heightOf(_width, pictured: _pictured);
  double get rowHeight => tileHeight + gap;

  double heightOf(int count) =>
      (count / columns).ceil() * rowHeight - gap + around * 2;

  SliverGridDelegate get delegate => SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: gap,
        mainAxisSpacing: gap,
        mainAxisExtent: tileHeight,
      );
}
