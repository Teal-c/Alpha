import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../messages.dart';
import '../options/options_panel.dart';
import '../alpha_theme.dart';
import '../widgets/lines_page.dart';
import '../widgets/main_menu.dart';

/// Every film and episode watched, day by day, finished ones included. What was
/// marked as seen the same day is one line per film or series.
class HistoryLayer extends StatefulWidget {
  const HistoryLayer({
    super.key,
    required this.catalogue,
    required this.menu,
    required this.onOpen,
    required this.onClose,
  });

  final Catalogue catalogue;
  final List<MenuEntry> menu;

  /// Opens the page of a title, on the episode watched. Without one, on the
  /// episode to go on with.
  final void Function(VideoTitle title, String? episodeKey) onOpen;
  final VoidCallback onClose;

  @override
  State<HistoryLayer> createState() => _HistoryLayerState();
}

class _HistoryLayerState extends State<HistoryLayer> {
  Catalogue get catalogue => widget.catalogue;

  @override
  void initState() {
    super.initState();
    // The names are known at once, the pictures come with the catalogue.
    // It says at once that it loads: not while the page is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(catalogue.loadAll());
    });
  }

  List<LineSection> get _sections {
    final now = DateTime.now();
    final days = <String, List<List<Watched>>>{};
    final marks = <(String, String), List<Watched>>{};
    for (final watched in catalogue.watching.history) {
      final day = dateName(watched.when, now);
      final together = watched.marked ? marks[(day, watched.titleKey)] : null;
      if (together != null) {
        together.add(watched);
        continue;
      }
      final line = [watched];
      (days[day] ??= []).add(line);
      if (watched.marked) marks[(day, watched.titleKey)] = line;
    }
    return [
      for (final MapEntry(key: day, value: lines) in days.entries)
        (
          day,
          [
            for (final videos in lines)
              videos.first.marked ? _marked(videos) : _line(videos.single),
          ],
        ),
    ];
  }

  /// "Ma série, S2 É3": the series, and the season.
  static final _episode = RegExp(r'^(.*), S(\d+) É\d+$', dotAll: true);

  Line _marked(List<Watched> videos) {
    final last = videos.first;
    final title = catalogue.titleOf(last.titleKey);
    final film = last.key == last.titleKey;
    final name = title?.name ??
        _episode.firstMatch(last.name)?[1] ??
        (last.name.isEmpty ? 'Titre sans nom' : last.name);
    final seasons = {
      for (final video in videos) ?_episode.firstMatch(video.name)?[2],
    };
    void open() => widget.onOpen(title!, null);
    void options() => unawaited(_options(
          videos,
          title,
          name,
          title == null ? null : open,
          'Ne plus marquer comme vu',
        ));
    return (
      icon: Icons.done_all_rounded,
      color: Tone.soft,
      picture: title?.poster,
      title: name,
      detail: [
        clock(last.when),
        if (!film && seasons.length == 1) 'saison ${seasons.single}',
        if (film)
          'marqué comme vu'
        else if (videos.length == 1)
          '1 épisode marqué comme vu'
        else
          '${videos.length} épisodes marqués comme vus',
        ?catalogue.nameAmongSources(last.key.split('/').first),
      ].join(', '),
      progress: 0,
      run: title == null ? options : open,
      options: options,
    );
  }

  Line _line(Watched watched) {
    final title = catalogue.titleOf(watched.titleKey);
    final source = catalogue.nameAmongSources(watched.key.split('/').first);
    final name = watched.name.isNotEmpty
        ? watched.name
        : title?.name ?? 'Titre sans nom';
    void open() => widget.onOpen(title!, watched.key);
    void options() => unawaited(_options(
          [watched],
          title,
          name,
          title == null ? null : open,
          'Retirer de l’historique',
        ));
    return (
      icon: Icons.movie_outlined,
      color: Tone.soft,
      picture: title?.poster,
      title: name,
      detail: [clock(watched.when), _state(watched), ?source].join(', '),
      progress: watched.finished ? 0 : watched.progress,
      run: title == null ? options : open,
      options: options,
    );
  }

  static String _state(Watched watched) => watched.finished
      ? 'vu en entier'
      : 'arrêté à ${elapsed(watched.at)} sur ${lengthName(watched.length)}';

  Future<void> _options(
    List<Watched> videos,
    VideoTitle? title,
    String name,
    VoidCallback? open,
    String remove,
  ) =>
      showOptions(
        context,
        title: name,
        subtitle: title == null && !catalogue.loadingAny
            ? 'N’est plus proposé par vos sources.'
            : '',
        changes: catalogue,
        options: () => [
          if (open != null)
            Option(Icons.info_outline_rounded, 'Ouvrir la fiche', open),
          Option(
            Icons.delete_outline_rounded,
            remove,
            () => setState(
              () => catalogue.watching.forgetAll([for (final v in videos) v.key]),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => LinesPage(
        title: 'Historique',
        empty: 'Rien pour l’instant. Les films et les épisodes regardés, ici '
            'ou sur vos autres appareils, apparaîtront par jour.',
        sections: _sections,
        menu: widget.menu,
        onClose: widget.onClose,
        pictured: true,
      );
}
