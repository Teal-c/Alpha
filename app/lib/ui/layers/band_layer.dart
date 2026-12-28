import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/library.dart';
import '../../playback/playback.dart';
import '../../playback/viewing.dart';
import '../alpha_theme.dart';
import '../press.dart';
import '../transport.dart';
import '../widgets/slide_to.dart';
import 'band_channels.dart';
import 'band_headline.dart';
import 'band_progress.dart';
import 'band_tiles.dart';
import 'transport_row.dart';

/// From top to bottom, as on the screen: Up goes to the one above.
enum BandRow { seek, transport, channels, actions }

/// What is on, over the bottom of the picture. Alone after a zap. With the
/// arrows: the channels under it, the playback buttons one step up, the
/// bar above them, and the options alone one step down.
class BandLayer extends StatefulWidget {
  const BandLayer({
    super.key,
    required this.viewing,
    required this.transport,
    required this.now,
    required this.row,
    required this.mouse,
    required this.actions,
    required this.onPlay,
    required this.onClear,
    required this.onClose,
  });

  final Viewing viewing;
  final Transport transport;
  final DateTime now;

  /// The row that takes the arrows at first, or null when only informing.
  final BandRow? row;

  /// Shows the playback buttons without taking the keys.
  final bool mouse;
  final List<QuickAction> actions;
  final ValueChanged<LibraryChannel> onPlay;

  /// Empties the recent channels.
  final VoidCallback onClear;
  final VoidCallback onClose;

  @override
  State<BandLayer> createState() => _BandLayerState();
}

class _BandLayerState extends State<BandLayer> {
  static const _patience = Duration(seconds: 8);

  /// What shows of the channels under the playback buttons.
  static const _peek = 46.0;

  final _keys = FocusNode(debugLabel: 'band');
  final _cards = ScrollController();
  final _tiles = ScrollController();
  late BandRow? _row = widget.row;
  late final _channels = BandChannels(
    library: library,
    playback: playback,
    onPlay: (item) => widget.onPlay(item),
    onClear: () => widget.onClear(),
    onSwitch: () => setState(() {}),
  );

  /// Straight on play or pause: OK twice pauses.
  late String _button = widget.transport.main;
  int _card = 0;
  int _tile = 0;
  Timer? _timer;

  Playback get playback => widget.viewing.playback;
  Library get library => widget.viewing.library;

  @override
  void initState() {
    super.initState();
    if (_row == null) return;
    _wait();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _keys.dispose();
    _cards.dispose();
    _tiles.dispose();
    super.dispose();
  }

  void _wait() {
    _timer?.cancel();
    _timer = Timer(_patience, () {
      if (!mounted) return;
      // A panel is open over the band: wait for its end.
      ModalRoute.of(context)?.isCurrent ?? true ? widget.onClose() : _wait();
    });
  }

  /// The buttons come and go with what plays: the choice follows the name.
  int get _buttonIndex {
    final buttons = widget.transport.buttons;
    final found = buttons.indexWhere((b) => b.label == _button);
    return found < 0 ? widget.transport.mainIndex : found;
  }

  void _climb(int step) {
    var index = _row!.index + step;
    // Nothing watched yet, in a film: no channel to offer.
    if (index == BandRow.channels.index &&
        _channels.entries(widget.now).isEmpty) {
      index += step;
    }
    if (index < 0 || index >= BandRow.values.length) return;
    final row = BandRow.values[index];
    // Nothing to do on a bar that cannot be moved.
    if (row == BandRow.seek && !widget.viewing.canSeek) return;
    setState(() {
      _row = row;
      // Always straight on play, in the middle.
      if (row == BandRow.transport) _button = widget.transport.main;
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    _wait();
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      if (event is KeyDownEvent || _repeats) _run();
    } else if (Press.isBack(key)) {
      if (event is KeyDownEvent) widget.onClose();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _move(-1, held: event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _move(1, held: event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (event is KeyDownEvent) _climb(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      if (event is KeyDownEvent) _climb(-1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Holding OK goes on moving in the video, and only that.
  bool get _repeats =>
      _row == BandRow.transport &&
      widget.transport.isMoving(widget.transport.buttons[_buttonIndex]);

  void _move(int step, {required bool held}) {
    switch (_row!) {
      case BandRow.seek:
        widget.viewing.seekBy(widget.viewing.step * step);
      case BandRow.transport:
        final next = widget.transport.following(_buttonIndex, step);
        setState(() => _button = widget.transport.buttons[next].label);
      case BandRow.channels:
        final entries = _channels.entries(widget.now);
        setState(
          () => _card = around(_card, step, entries.length, held: held),
        );
        _reveal(
          _cards,
          entries.take(_card).fold(0, (sum, e) => sum + e.width),
          entries[_card].width,
        );
      case BandRow.actions:
        setState(
          () => _tile = (_tile + step).clamp(0, widget.actions.length - 1),
        );
        _reveal(_tiles, _tile * QuickTile.width, QuickTile.width);
    }
  }

  void _reveal(ScrollController row, double left, double width) {
    final view = row.position.viewportDimension;
    row.slideTo(left - view / 2 + width / 2);
  }

  void _run() {
    switch (_row!) {
      case BandRow.seek:
        unawaited(playback.pauseOrRetry());
      case BandRow.transport:
        final transport = widget.transport;
        final button = transport.buttons[_buttonIndex];
        button.run?.call();
        // Play becomes pause under the same finger.
        if (button.label == transport.main) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _button = widget.transport.main);
          });
        }
      case BandRow.channels:
        final entries = _channels.entries(widget.now);
        entries.elementAtOrNull(min(_card, entries.length - 1))?.run();
      case BandRow.actions:
        widget.actions[_tile.clamp(0, widget.actions.length - 1)].run();
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = playback.current;
    final shown = playback.replay ?? library.onAir(item, widget.now);
    final buttons = widget.mouse && _row == null ||
        _row == BandRow.seek ||
        _row == BandRow.transport;
    return Focus(
      focusNode: _keys,
      canRequestFocus: _row != null,
      onKeyEvent: _onKey,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Tone.ground.withValues(alpha: 0),
              Tone.ground.withValues(alpha: 0.82),
              Tone.ground.withValues(alpha: 0.96),
            ],
            stops: const [0, 0.45, 1],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.only(top: 70, bottom: buttons && _row != null ? 0 : 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_row == BandRow.actions)
                SizedBox(height: QuickTile.height, child: _actionRow())
              else ...[
                if (item != null || playback.feature != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 48),
                    child: BandHeadline(
                      library: library,
                      playback: playback,
                      now: widget.now,
                      shown: shown,
                    ),
                  ),
                if (shown != null || playback.length > Duration.zero)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(48, 12, 48, 0),
                    child: BandProgress(
                      viewing: widget.viewing,
                      shown: shown,
                      now: widget.now,
                      lit: _row == BandRow.seek,
                    ),
                  ),
                _Slide(
                  height: buttons ? TransportRow.height + 6 : 0,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(42, 6, 42, 0),
                    child: TransportRow(
                      time: BandTime(
                        viewing: widget.viewing,
                        shown: shown,
                        now: widget.now,
                      ),
                      buttons: widget.transport.buttons,
                      main: widget.transport.mainIndex,
                      split: widget.transport.split,
                      lit: _row == BandRow.transport ? _buttonIndex : null,
                    ),
                  ),
                ),
                if (_row != null)
                  _Slide(
                    height: buttons ? _peek : BandCard.height + 10,
                    child: AnimatedOpacity(
                      duration: slideTime,
                      opacity: buttons ? 0.7 : 1,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: SizedBox(
                          height: BandCard.height,
                          child: _channelRow(),
                        ),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _channelRow() {
    final entries = _channels.entries(widget.now);
    final chosen = min(_card, entries.length - 1);
    return ListView.builder(
      controller: _cards,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 42),
      itemExtentBuilder: (index, _) => entries.elementAtOrNull(index)?.width,
      itemCount: entries.length,
      itemBuilder: (_, index) => entries[index].build(
        lit: _row == BandRow.channels && index == chosen,
      ),
    );
  }

  Widget _actionRow() => ListView.builder(
        controller: _tiles,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 42),
        itemExtent: QuickTile.width,
        itemCount: widget.actions.length,
        itemBuilder: (_, index) =>
            QuickTile(widget.actions[index], lit: index == _tile),
      );
}

/// Opens and closes from its top, whatever is inside.
class _Slide extends StatelessWidget {
  const _Slide({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        excluding: height == 0,
        child: AnimatedContainer(
          duration: slideTime,
          curve: slideCurve,
          height: height,
          clipBehavior: Clip.hardEdge,
          decoration: const BoxDecoration(),
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: 0,
            maxHeight: double.infinity,
            child: child,
          ),
        ),
      );
}
