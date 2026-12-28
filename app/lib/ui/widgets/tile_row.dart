import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../alpha_theme.dart';
import 'slide_to.dart';
import 'tile_frame.dart';

/// A titled line of tiles. The keys are for the page:
/// it says which tile is chosen.
class TileRow extends StatefulWidget {
  const TileRow({
    super.key,
    required this.title,
    required this.count,
    required this.selected,
    required this.lit,
    required this.width,
    required this.height,
    required this.tile,
  });

  static const headHeight = 32.0;
  static const _gap = 18.0;

  /// Around the tiles: the chosen one is larger than its place.
  static const _around = 6.0;

  /// The same as the picture above.
  static const side = 20.0;

  /// With its title, for tiles [height] high.
  static double heightOf(double height) => headHeight + height + _around * 2;

  final String title;

  /// Null while they load.
  final int? count;
  final int selected;
  final bool lit;
  final double width;
  final double height;
  final IndexedWidgetBuilder tile;

  @override
  State<TileRow> createState() => _TileRowState();
}

class _TileRowState extends State<TileRow> {
  late final _tiles = ScrollController(
    initialScrollOffset: _offsetOf(widget.selected),
  );

  double get _step => widget.width + TileRow._gap;

  /// The one before stays in view: there is something on the left.
  double _offsetOf(int index) => index < 2 ? 0 : (index - 1) * _step;

  @override
  void didUpdateWidget(TileRow old) {
    super.didUpdateWidget(old);
    if (widget.selected != old.selected && widget.lit) {
      _tiles.slideTo(_offsetOf(widget.selected), milliseconds: 160);
    }
  }

  @override
  void dispose() {
    _tiles.dispose();
    super.dispose();
  }

  void _page(int way) {
    if (!_tiles.hasClients) return;
    final view = _tiles.position.viewportDimension;
    final tiles = (view / _step).floor().clamp(1, 20);
    _tiles.slideTo(_tiles.offset + way * tiles * _step, milliseconds: 220);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: TileRow.heightOf(widget.height),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: TileRow.headHeight,
              child: LayoutBuilder(builder: _head),
            ),
            Expanded(
              child: ListView.builder(
                controller: _tiles,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: TileRow.side,
                  vertical: TileRow._around,
                ),
                itemExtent: _step,
                itemCount: widget.count ?? 8,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(right: TileRow._gap),
                  child: widget.count == null
                      ? const _Waiting()
                      : widget.tile(context, index),
                ),
              ),
            ),
          ],
        ),
      );

  bool _fits(double room) =>
      (widget.count ?? 0) * _step + TileRow.side <= room;

  Widget _head(BuildContext context, BoxConstraints size) => Padding(
        padding: const EdgeInsets.only(left: TileRow.side, right: 24),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: widget.lit ? Tone.text : Tone.soft,
                ),
              ),
            ),
            // A mouse has no left nor right.
            if (!Platform.isAndroid && !_fits(size.maxWidth))
              ExcludeFocus(
                child: Row(
                  children: [
                    _arrow(Icons.chevron_left_rounded, 'Avant', -1),
                    _arrow(Icons.chevron_right_rounded, 'Après', 1),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _arrow(IconData icon, String label, int way) => IconButton(
        tooltip: '$label : ${widget.title}',
        onPressed: () => _page(way),
        iconSize: 24,
        color: Tone.soft,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        icon: Icon(icon),
      );
}

/// The place of a tile that is not known yet.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.only(bottom: TileFrame.captionHeight),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Tone.panel,
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
        ),
      );
}
