import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/catalogue.dart';
import '../phone/phone.dart';
import '../press.dart';
import '../alpha_theme.dart';
import '../widgets/slide_to.dart';
import 'trailer_player.dart';
import 'trailer_row.dart';

/// The videos of [title] in a window over its page: first the list, then the
/// chosen one in the same place.
Future<void> showTrailers(
  BuildContext context,
  VideoTitle title,
  List<TitleVideo> videos,
) =>
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fermer',
      barrierColor: const Color(0xCC000000),
      transitionDuration: const Duration(milliseconds: 160),
      transitionBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
      pageBuilder: (_, _, _) => SafeArea(
        child: Center(child: TrailersWindow(title: title, videos: videos)),
      ),
    );

class TrailersWindow extends StatefulWidget {
  const TrailersWindow({super.key, required this.title, required this.videos});

  final VideoTitle title;
  final List<TitleVideo> videos;

  @override
  State<TrailersWindow> createState() => _TrailersWindowState();
}

class _TrailersWindowState extends State<TrailersWindow> {
  static const _header = 60.0;

  final _keys = FocusNode(debugLabel: 'trailers');
  final _press = Press();
  late ScrollController _rows = ScrollController();
  int _index = 0;
  TitleVideo? _playing;

  @override
  void initState() {
    super.initState();
    _takeKeys();
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    super.dispose();
  }

  void _takeKeys() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _playing == null) _keys.requestFocus();
      });

  void _play(int index) => setState(() {
        _index = index;
        _playing = widget.videos[index];
      });

  /// On the video that was playing, to choose the next one.
  void _toList() {
    _rows.dispose();
    _rows = ScrollController(
      initialScrollOffset: max(0, _index - 2) * TrailerRow.height,
    );
    setState(() => _playing = null);
    _takeKeys();
  }

  void _close() => Navigator.of(context).pop();

  void _move(int step, bool held) {
    setState(
      () => _index = around(_index, step, widget.videos.length, held: held),
    );
    _rows.slideTo(
      (_index + 0.5) * TrailerRow.height -
          _rows.position.viewportDimension / 2,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _press.handle(
        event,
        short: () => _play(_index),
        long: () => _play(_index),
      );
    }
    if (event is KeyUpEvent) return KeyEventResult.handled;
    if (event is KeyDownEvent && Press.isBack(key)) {
      _close();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1, event is KeyRepeatEvent);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _move(1, event is KeyRepeatEvent);
    }
    return KeyEventResult.handled;
  }

  /// As large as it can be, with a picture of 16 by 9 under the title.
  Size _sizeIn(BuildContext context) {
    final room = MediaQuery.sizeOf(context);
    final margin = Phone.of(context) ? 12.0 : 48.0;
    final width = min(
      room.width - 2 * margin,
      (room.height - 2 * margin - _header) * 16 / 9,
    );
    final height = width * 9 / 16 + _header;
    // A phone that stands has room for more of the list.
    return Size(
      width,
      _playing == null && Phone.of(context)
          ? max(height, room.height * 0.7)
          : height,
    );
  }

  @override
  Widget build(BuildContext context) {
    final playing = _playing;
    return PopScope(
      // Back first returns to the list.
      canPop: playing == null,
      onPopInvokedWithResult: (gone, _) {
        if (!gone) _toList();
      },
      child: SizedBox.fromSize(
        size: _sizeIn(context),
        child: Material(
          color: Tone.panel,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(14),
          child: Column(
            children: [
              SizedBox(height: _header, child: _top(playing)),
              Expanded(
                child: playing == null
                    ? _list()
                    : TrailerPlayer(
                        playing,
                        key: ValueKey(playing.id),
                        onClose: _toList,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _top(TitleVideo? playing) => ExcludeFocus(
        child: Row(
          children: [
            const SizedBox(width: 8),
            if (playing != null)
              IconButton(
                tooltip: 'Voir la liste',
                onPressed: _toList,
                icon: const Icon(Icons.arrow_back_rounded),
              )
            else
              const SizedBox(width: 12),
            Expanded(
              child: Text(
                playing?.name ?? 'Bandes-annonces, ${widget.title.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Fermer',
              onPressed: _close,
              icon: const Icon(Icons.close_rounded),
            ),
            const SizedBox(width: 8),
          ],
        ),
      );

  Widget _list() => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: ListView.builder(
          controller: _rows,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          itemExtent: TrailerRow.height,
          itemCount: widget.videos.length,
          itemBuilder: (context, index) => TrailerRow(
            widget.videos[index],
            lit: index == _index && !Phone.of(context),
            onTap: () => _play(index),
          ),
        ),
      );
}
