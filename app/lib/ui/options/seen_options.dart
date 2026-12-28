import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/seen_videos.dart';
import '../messages.dart';
import 'options_panel.dart';

/// What [episode] is about and what can be done on it, then what to mark as seen: the episode, all
/// those up to it, its season, the series. Without episode, [season] alone.
Future<void> showSeenOptions(
  BuildContext context,
  Catalogue catalogue,
  VideoTitle title, {
  required List<Episode> all,
  required int season,
  Episode? episode,
  void Function(Episode episode, bool restart)? onPlay,
}) =>
    showOptions(
      context,
      title: episode?.name ?? title.name,
      subtitle: episode == null
          ? 'Épisodes vus'
          : episode.plot.isEmpty
              ? episodeName(episode)
              : episode.plot,
      subtitleLines: 12,
      changes: catalogue,
      options: () => [
        if (episode != null && onPlay != null)
          ..._play(catalogue, title, episode, onPlay),
        if (episode != null)
          _mark(
            catalogue,
            title,
            [episode],
            'Marquer comme vu',
            'Marquer comme non vu',
          ),
        if (episode != null)
          if (all.take(all.indexOf(episode) + 1).toList() case final before
              when before.length > 1 && !catalogue.areSeen(title, before))
            _mark(catalogue, title, before, 'Marquer jusqu’ici comme vu', ''),
        _mark(
          catalogue,
          title,
          [for (final e in all) if (e.season == season) e],
          'Marquer la saison $season comme vue',
          'Saison $season comme non vue',
        ),
        _mark(
          catalogue,
          title,
          all,
          'Marquer la série comme vue',
          'Série comme non vue',
        ),
      ],
    );

List<Option> _play(
  Catalogue catalogue,
  VideoTitle title,
  Episode episode,
  void Function(Episode episode, bool restart) onPlay,
) {
  final video = catalogue.feature(title, episode);
  final watched = video == null ? null : catalogue.watching.of(video.key);
  final halfway = watched != null && !watched.finished;
  return [
    Option(
      Icons.play_arrow_rounded,
      halfway ? 'Reprendre à ${elapsed(watched.at)}' : 'Regarder',
      () => onPlay(episode, false),
    ),
    if (halfway)
      Option(
        Icons.replay_rounded,
        'Depuis le début',
        () => onPlay(episode, true),
      ),
  ];
}

Option _mark(
  Catalogue catalogue,
  VideoTitle title,
  List<Episode> episodes,
  String seen,
  String unseen,
) {
  final all = catalogue.areSeen(title, episodes);
  return Option(
    all ? Icons.remove_done_rounded : Icons.done_all_rounded,
    all ? unseen : seen,
    () => catalogue.setSeen(title, episodes, !all),
  );
}
