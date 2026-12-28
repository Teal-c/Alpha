import 'package:material_ui/material_ui.dart';

import '../../playback/playback.dart';
import '../messages.dart';
import 'options_panel.dart';

const formatNames = {
  PictureFormat.fit: 'Image entière',
  PictureFormat.fill: 'Remplir l’écran',
  PictureFormat.stretch: 'Étirer',
  PictureFormat.wide: '16:9',
  PictureFormat.classic: '4:3',
};

Future<void> showAudio(BuildContext context, Playback playback) => showOptions(
      context,
      title: 'Pistes audio',
      changes: playback,
      options: () => [
        for (final (index, track) in playback.audioTracks.indexed)
          Option(
            null,
            trackName(track.title, track.language, index),
            () => playback.chooseAudio(track),
            checked: track.id == playback.audioTrack?.id,
            value: track.codec,
          ),
      ],
    );

Future<void> showSubtitles(BuildContext context, Playback playback) =>
    showOptions(
      context,
      title: 'Sous-titres',
      subtitle: playback.subtitles.isEmpty
          ? 'Cette chaîne n’en propose pas.'
          : '',
      changes: playback,
      options: () => [
        Option(
          null,
          'Sans sous-titres',
          () => playback.chooseSubtitle(null),
          checked: playback.subtitle == null,
        ),
        for (final (index, track) in playback.subtitles.indexed)
          Option(
            null,
            trackName(track.title, track.language, index),
            () => playback.chooseSubtitle(track),
            checked: track.id == playback.subtitle?.id,
          ),
      ],
    );

Future<void> showFormat(BuildContext context, Playback playback) => showOptions(
      context,
      title: 'Format de l’image',
      changes: playback,
      options: () => [
        for (final MapEntry(key: format, value: name) in formatNames.entries)
          Option(
            null,
            name,
            () => playback.chooseFormat(format),
            checked: format == playback.format,
          ),
      ],
    );

Future<void> showSoundDelay(BuildContext context, Playback playback) =>
    showOptions(
      context,
      title: 'Décalage du son',
      subtitle: '${playback.soundDelay} ms, jusqu’au changement de chaîne',
      changes: playback,
      options: () => [
        for (final step in const [50, -50, 250, -250])
          Option(
            step > 0 ? Icons.add_rounded : Icons.remove_rounded,
            step > 0 ? 'Son plus tard' : 'Son plus tôt',
            () => playback.delaySound(playback.soundDelay + step),
            value: '${step.abs()} ms',
            stays: true,
          ),
        Option(
          Icons.restart_alt_rounded,
          'Remettre à zéro',
          () => playback.delaySound(0),
          value: '${playback.soundDelay} ms',
          stays: true,
        ),
      ],
    );

Future<void> showSleep(BuildContext context, Playback playback) => showOptions(
      context,
      title: 'Minuterie',
      subtitle: 'La lecture s’arrête toute seule.',
      changes: playback,
      options: () => [
        for (final minutes in const [15, 30, 60, 90, 120])
          Option(
            Icons.bedtime_outlined,
            'Dans $minutes minutes',
            () => playback.sleepAfter(minutes),
          ),
        if (playback.sleepAt != null)
          Option(
            Icons.close_rounded,
            'Annuler la minuterie',
            () => playback.sleepAfter(0),
          ),
      ],
    );

Future<void> showSpeed(BuildContext context, Playback playback) => showOptions(
      context,
      title: 'Vitesse de lecture',
      changes: playback,
      options: () => [
        for (final speed in const [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
          Option(
            null,
            speed == 1 ? 'Normale' : '× ${speedName(speed)}',
            () => playback.chooseSpeed(speed),
            checked: speed == playback.speed,
          ),
      ],
    );

Future<void> showVolume(
  BuildContext context,
  Playback playback,
  ValueChanged<double> onChanged,
) =>
    showOptions(
      context,
      title: 'Volume',
      changes: playback,
      options: () => [
        for (final step in const [10, -10])
          Option(
            step > 0 ? Icons.volume_up_rounded : Icons.volume_down_rounded,
            step > 0 ? 'Plus fort' : 'Moins fort',
            () {
              playback.setVolume(playback.volume + step);
              onChanged(playback.volume);
            },
            value: '${playback.volume.round()} %',
            stays: true,
          ),
        Option(
          Icons.volume_off_rounded,
          playback.muted ? 'Remettre le son' : 'Couper le son',
          playback.toggleMute,
          stays: true,
        ),
      ],
    );
