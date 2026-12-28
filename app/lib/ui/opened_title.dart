import 'package:material_ui/material_ui.dart';

import 'dart:async';
import 'dart:math';

import '../core/catalogue.dart';
import '../core/seen_videos.dart';
import '../core/sources/source_exception.dart';
import 'messages.dart';
import 'options/about_panel.dart';
import 'options/options_panel.dart';
import 'options/seen_options.dart';
import 'trailers/trailer_view.dart';
import 'trailers/trailers_window.dart';

/// [plays] is true for those that start the video.
typedef TitleButton = ({
  IconData icon,
  String label,
  bool plays,
  VoidCallback run,
});

/// What every page of a title knows and does, however it is drawn.
mixin OpenedTitle<T extends StatefulWidget> on State<T> {
  Catalogue get catalogue;
  VideoTitle get title;

  /// The episode to show first, instead of the one to go on with.
  String? get episodeKey;
  void Function(Feature video, Duration from) get onPlay;

  /// What the list says of it at once, then its page.
  TitleDetails? details;

  /// What TMDB says of it, when it knows it.
  TitleFacts? facts;

  /// The page came, with the episodes.
  bool _loaded = false;
  bool failed = false;
  int season = 0;

  Watching get watching => catalogue.watching;
  bool get isFilm => title.kind == TitleKind.film;

  List<Episode> get allEpisodes => details?.episodes ?? const [];
  List<int> get seasons => {for (final e in allEpisodes) e.season}.toList();
  List<Episode> get episodes => [
        for (final e in allEpisodes)
          if (e.season == seasons.elementAtOrNull(season)) e,
      ];

  /// One picture is enough: the others keep their place.
  bool get pictured => episodes.any((e) => e.picture != null);

  /// That of TMDB is always in French.
  String get plot => switch (facts?.plot) {
        final plot? when plot.isNotEmpty => plot,
        _ => details?.plot ?? '',
      };

  Uri? get backdrop => details?.backdrop ?? facts?.backdrop;

  /// The votes of TMDB, else what the source says. Null without any.
  ({double value, String from})? get rating => switch (facts?.rating) {
        final value? when value > 0 => (value: value, from: 'TMDB'),
        _ when title.rating > 0 => (
            value: title.rating,
            from: catalogue.sourceName(title),
          ),
        _ => null,
      };

  String get makers => switch (facts?.makers) {
        final names? when names.isNotEmpty => names.join(', '),
        _ => details?.director ?? '',
      };

  /// Those of TMDB have a face; else the names that the source gives.
  List<Person> get people => switch (facts?.cast) {
        final cast? when cast.isNotEmpty => cast,
        _ => [
            for (final name in (details?.cast ?? '').split(','))
              if (name.trim().isNotEmpty) Person(name: name.trim()),
          ],
      };

  List<TitleVideo> get videos =>
      TrailerView.available ? facts?.videos ?? const [] : const [];

  void openTrailers() => unawaited(showTrailers(context, title, videos));
  void openAbout() => unawaited(showAbout(context, this));

  /// What the page is for is still to come: the episodes, or the story.
  bool get _lacking => isFilm ? plot.isEmpty : allEpisodes.isEmpty;
  bool get waiting => _lacking && !_loaded && !failed;

  /// In the place of what is to come, or of what will not.
  String? get emptyText => !_lacking
      ? null
      : waiting
          ? isFilm
              ? 'Chargement de la description…'
              : 'Chargement des épisodes…'
          : isFilm
              ? null
              : failed
                  ? 'La source ne donne pas les épisodes pour le moment.'
                  : 'Aucun épisode pour le moment.';

  /// With how many there are.
  String get seasonName {
    final seasons = this.seasons;
    final number = seasons.elementAtOrNull(season) ?? 1;
    // The source may lack some: the last number says more than the count.
    return 'Saison $number/${seasons.fold(number, max)}';
  }

  /// However many there are, they are all in the list.
  void chooseSeason(ValueChanged<int> onChosen) => unawaited(showOptions(
        context,
        title: 'Saisons',
        subtitle: title.name,
        changes: catalogue,
        start: season,
        options: () => [
          for (final (index, number) in seasons.indexed)
            Option(
              index == season
                  ? Icons.check_rounded
                  : Icons.video_library_outlined,
              'Saison $number',
              () => onChosen(index),
              value: _countOf(number),
            ),
        ],
      ));

  String _countOf(int season) {
    final count = allEpisodes.where((e) => e.season == season).length;
    return '$count épisode${count > 1 ? 's' : ''}';
  }

  String get summary => [
        title.year,
        if (details case final details? when details.length > Duration.zero)
          lengthName(details.length),
        details?.genre ?? '',
        if (makers.isNotEmpty) 'de $makers',
      ].where((t) => t.isNotEmpty).join(', ');

  /// The season is open. [next] is the episode to show in it, [asked] for by
  /// name or the one to go on with.
  void onEpisode(Episode next, {required bool asked}) {}

  void onForgotten() {}

  /// Newer details came: the lines may have moved.
  void onRenewed(List<Episode> before) {}

  /// At once from the device, then what is new from the source.
  Future<void> loadDetails() async {
    details = _listed;
    unawaited(_loadFacts());
    try {
      final known = await catalogue.knownDetails(title);
      if (!mounted) return;
      if (known != null) _show(known);
      final found = await catalogue.newDetails(title);
      if (!mounted || found == null) return;
      known == null ? _show(found) : _renew(found);
    } on SourceException {
      if (mounted && !_loaded) setState(() => failed = true);
    }
  }

  Future<void> _loadFacts() async {
    for (final asked in [catalogue.knownFacts, catalogue.newFacts]) {
      final found = await asked(title);
      if (!mounted) return;
      if (found != null) setState(() => facts = found);
    }
  }

  TitleDetails? get _listed =>
      title.summary ?? catalogue.titleOf(title.key)?.summary;

  void _show(TitleDetails found) => setState(() {
        _loaded = true;
        details = found.or(_listed);
        final asked = found.episodes
            .where((e) => catalogue.feature(title, e)?.key == episodeKey)
            .firstOrNull;
        final next = asked ?? catalogue.nextEpisode(title, found.episodes);
        if (next == null) return;
        season = seasons.indexOf(next.season);
        onEpisode(next, asked: asked != null);
      });

  /// Nothing moves under the eyes: same season, same episode.
  void _renew(TitleDetails found) {
    if (allEpisodes.isEmpty) return _show(found);
    setState(() {
      final before = episodes;
      final number = seasons.elementAtOrNull(season);
      details = found.or(_listed);
      season = seasons.contains(number) ? seasons.indexOf(number!) : 0;
      onRenewed(before);
    });
  }

  /// What to mark as seen, on [episode] or on the open season.
  void showOptionsOf([Episode? episode]) {
    final number = episode?.season ?? seasons.elementAtOrNull(season);
    if (number == null) return;
    unawaited(showSeenOptions(
      context,
      catalogue,
      title,
      all: allEpisodes,
      season: number,
      episode: episode,
      onPlay: watch,
    ).then((_) {
      if (mounted) setState(() {});
    }));
  }

  void _setFilmSeen(bool seen) =>
      setState(() => catalogue.setSeen(title, [null], seen));

  Watched? watchedOf(Episode? episode) {
    final video = catalogue.feature(title, episode);
    return video == null ? null : watching.of(video.key);
  }

  /// Goes on where it was left, unless [restart] or already finished.
  void watch([Episode? episode, bool restart = false]) {
    final video = catalogue.feature(title, episode);
    if (video == null) return;
    final watched = watching.of(video.key);
    final from = restart || watched == null || watched.finished
        ? Duration.zero
        : watched.at;
    onPlay(video, from);
  }

  List<TitleButton> get buttons {
    final next = catalogue.nextEpisode(title, allEpisodes);
    final watched = isFilm || next != null ? watchedOf(next) : null;
    final halfway = watched != null && !watched.finished;
    final what = next == null ? '' : ' S${next.season} É${next.number}';
    final listed = watching.list.contains(title.key);
    return [
      if (isFilm || next != null)
        (
          icon: Icons.play_arrow_rounded,
          label: halfway
              ? 'Reprendre$what à ${elapsed(watched.at)}'
              : 'Regarder$what',
          plays: true,
          run: () => watch(next),
        ),
      if (halfway)
        (
          icon: Icons.replay_rounded,
          label: 'Depuis le début',
          plays: true,
          run: () => watch(next, true),
        ),
      (
        icon: listed ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
        label: listed ? 'Retirer de ma liste' : 'Ajouter à ma liste',
        plays: false,
        run: () => setState(() => catalogue.toggleList(title)),
      ),
      if (isFilm)
        catalogue.isSeen(title, null)
            ? (
                icon: Icons.remove_done_rounded,
                label: 'Marquer comme non vu',
                plays: false,
                run: () => _setFilmSeen(false),
              )
            : (
                icon: Icons.done_all_rounded,
                label: 'Marquer comme vu',
                plays: false,
                run: () => _setFilmSeen(true),
              )
      else if (allEpisodes.isNotEmpty)
        (
          icon: Icons.done_all_rounded,
          label: 'Épisodes vus',
          plays: false,
          run: showOptionsOf,
        ),
      if (watching.lastOf(title.key)?.marked == false)
        (
          icon: Icons.history_toggle_off_rounded,
          label: 'Oublier ma position',
          plays: false,
          run: () => setState(() {
                watching.forget(title.key);
                onForgotten();
              }),
        ),
    ];
  }
}
