import 'package:material_ui/material_ui.dart';

import '../playback/playback.dart';
import '../playback/viewing.dart';
import 'layers/transport_row.dart';
import 'messages.dart';

/// The playback buttons of the moment. Those that cannot be used now stay in
/// their place, dimmed.
class Transport {
  Transport(
    this._viewing, {
    required VoidCallback? onPrevious,
    required VoidCallback? onNext,
    required List<TransportButton> extras,
  }) {
    final playback = _viewing.playback;
    final video = playback.feature != null;
    final what = video ? 'Épisode' : 'Programme';
    final back = _viewing.canSeek;
    final late = playback.replay != null || playback.delayed;
    final film = video && playback.feature!.episode == null;
    final moving = <TransportButton>[
      if (!film)
        (
          icon: Icons.skip_previous_rounded,
          label: '$what précédent',
          run: onPrevious,
        ),
      (
        icon: Icons.fast_rewind_rounded,
        label: 'Reculer de $_step',
        run: back ? () => _viewing.seekBy(-_viewing.step) : null,
      ),
      (
        icon: _failed
            ? Icons.refresh_rounded
            : playback.paused
                ? Icons.play_arrow_rounded
                : Icons.pause_rounded,
        label: main,
        run: playback.pauseOrRetry,
      ),
      (
        icon: Icons.fast_forward_rounded,
        label: 'Avancer de $_step',
        run: playback.canSeek ? () => _viewing.seekBy(_viewing.step) : null,
      ),
      if (!film)
        (icon: Icons.skip_next_rounded, label: '$what suivant', run: onNext),
    ];
    split = moving.length;
    buttons = [
      ...moving,
      (
        icon: Icons.replay_rounded,
        label: 'Regarder depuis le début',
        run: back ? () => _viewing.seekTo(Duration.zero) : null,
      ),
      if (!video)
        (
          icon: Icons.sensors_rounded,
          label: 'Revenir au direct',
          run: late ? playback.backToLive : null,
        ),
      ...extras,
    ];
  }

  final Viewing _viewing;
  late final List<TransportButton> buttons;

  /// The first button of the right end.
  late final int split;

  bool get _failed => _viewing.playback.status == PlaybackStatus.failed;
  String get main => _failed
      ? 'Réessayer'
      : _viewing.playback.paused
          ? 'Lecture'
          : 'Pause';
  int get mainIndex => buttons.indexWhere((b) => b.label == main);
  String get _step => stepName(_viewing.step);

  /// The next button that can be used, or [from] at the ends.
  int following(int from, int step) {
    for (var i = from + step; i >= 0 && i < buttons.length; i += step) {
      if (buttons[i].run != null) return i;
    }
    return from;
  }

  bool isMoving(TransportButton button) =>
      button.icon == Icons.fast_rewind_rounded ||
      button.icon == Icons.fast_forward_rounded;
}
