import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/title_facts.dart';
import '../press.dart';
import '../widgets/alpha_loader.dart';
import '../widgets/title_widgets.dart';
import 'trailer_view.dart';

/// Plays [video] in the window. The keys come here, never to the page of
/// YouTube: OK pauses, Left and Right move, Back returns to the list.
class TrailerPlayer extends StatefulWidget {
  const TrailerPlayer(this.video, {super.key, required this.onClose});

  final TitleVideo video;
  final VoidCallback onClose;

  @override
  State<TrailerPlayer> createState() => _TrailerPlayerState();
}

class _TrailerPlayerState extends State<TrailerPlayer> {
  static const _step = 10;

  /// The page may never answer, behind some networks.
  static const _patience = Duration(seconds: 20);

  final _keys = FocusNode(debugLabel: 'trailer');
  late final TrailerView? _view = TrailerView.create(_onEvent);
  Timer? _waited;
  bool _ready = false;
  bool _started = false;
  String? _failure;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
    unawaited(_open());
  }

  Future<void> _open() async {
    const none = 'Cet appareil n’a pas de quoi lire les vidéos de YouTube.';
    final view = _view;
    if (view == null) return setState(() => _failure = none);
    try {
      await view.open(widget.video.id);
    } on Object {
      if (mounted) setState(() => _failure = none);
      return;
    }
    if (!mounted) return unawaited(view.close());
    setState(() => _ready = true);
    _waited = Timer(_patience, () {
      if (!_started) _onEvent(TrailerEvent.unreachable);
    });
  }

  void _onEvent(TrailerEvent event) {
    if (!mounted) return;
    switch (event) {
      case TrailerEvent.playing:
        if (!_started) setState(() => _started = true);
      case TrailerEvent.ended:
        widget.onClose();
      case TrailerEvent.refused:
        setState(() => _failure =
            'YouTube ne laisse pas lire cette vidéo ici. Essayez-en une autre.');
      case TrailerEvent.unreachable:
        setState(() => _failure = 'YouTube ne répond pas pour le moment.');
    }
  }

  @override
  void dispose() {
    _waited?.cancel();
    _keys.dispose();
    // Otherwise it closes once open.
    if (_ready) unawaited(_view?.close());
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final view = _ready && _failure == null ? _view : null;
    if (event is KeyDownEvent && Press.isBack(key)) {
      widget.onClose();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(view?.seek(-_step));
    } else if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(view?.seek(_step));
    } else if (event is KeyDownEvent &&
        (Press.isOk(key) ||
            key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.mediaPlayPause)) {
      _failure == null ? unawaited(view?.toggle()) : widget.onClose();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_ready && _failure == null)
                ExcludeFocus(child: _view!.build(context)),
              if (_failure case final failure?)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          failure,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 20, height: 1.4),
                        ),
                        const SizedBox(height: 18),
                        // The keys stay with the window: OK runs it.
                        Pill('Voir la liste', lit: true, onTap: widget.onClose),
                      ],
                    ),
                  ),
                )
              else if (!_started)
                const IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black,
                    child: Center(child: AlphaLoader(size: 84)),
                  ),
                ),
            ],
          ),
        ),
      );
}
