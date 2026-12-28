import 'package:material_ui/material_ui.dart';

import '../core/sync/now_playing.dart';
import '../playback/one_place.dart';
import 'options/options_panel.dart';

final _still = ValueNotifier(0);

String _shown(NowPlaying what) => switch (what) {
      NowPlaying(kind: PlayingKind.video) => what.name,
      NowPlaying(:final programme?) => '${what.name}, ${programme.title}',
      _ => what.name,
    };

/// Another device plays: go on here, or leave it. [onAccept] comes first.
Future<void> showConflict(
  BuildContext context,
  Conflict conflict, {
  required VoidCallback onAccept,
}) {
  final Conflict(:there, :named, :wanted, :watch, :resume) = conflict;
  Option accept(String label, VoidCallback run) =>
      Option(Icons.play_arrow_rounded, label, () {
        onAccept();
        run();
      });
  return showOptions(
    context,
    title: 'Lecture en cours sur ${there.device}',
    subtitle: named ? _shown(there.what) : '',
    changes: _still,
    options: () => [
      const Option.title('Continuer ici l’arrêtera là-bas'),
      if (watch != null) accept('Regarder $wanted ici', watch),
      if (resume != null) accept('Reprendre ${there.what.name} ici', resume),
      Option(Icons.close_rounded, 'Ne rien changer', () {}),
    ],
  );
}

/// The picture left this device.
Future<void> showTaken(
  BuildContext context,
  String device, {
  required VoidCallback onBack,
}) =>
    showOptions(
      context,
      title: 'La lecture continue sur $device',
      subtitle: 'Un seul appareil à la fois avec cette source.',
      changes: _still,
      options: () => [
        Option(Icons.live_tv_rounded, 'Aller au guide', () {}),
        Option(Icons.undo_rounded, 'Reprendre ici', onBack),
      ],
    );
