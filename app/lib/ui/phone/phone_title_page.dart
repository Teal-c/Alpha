import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../opened_title.dart';
import '../alpha_theme.dart';
import '../widgets/episode_grid.dart';
import '../widgets/episode_tile.dart';
import '../widgets/kept_image.dart';
import '../widgets/pane.dart';
import '../widgets/people_list.dart';
import '../widgets/people_row.dart';
import '../widgets/poster.dart';
import '../widgets/rating_tag.dart';
import '../widgets/title_fit.dart';
import '../widgets/title_widgets.dart';

/// Everything about a film or a series, from top to bottom.
class PhoneTitlePage extends StatefulWidget {
  const PhoneTitlePage({
    super.key,
    required this.catalogue,
    required this.title,
    this.episodeKey,
    this.playing,
    required this.onPlay,
    required this.onClose,
  });

  final Catalogue catalogue;
  final VideoTitle title;
  final String? episodeKey;

  /// The key of the video on the picture above, when it is of this title.
  final String? playing;
  final void Function(Feature video, Duration from) onPlay;
  final VoidCallback onClose;

  @override
  State<PhoneTitlePage> createState() => _PhoneTitlePageState();
}

class _PhoneTitlePageState extends State<PhoneTitlePage> with OpenedTitle {
  static const _poster = 116.0;
  static const _story = TextStyle(fontSize: 16, height: 1.45);
  static const _storyLines = 3;

  bool _whole = false;

  @override
  Catalogue get catalogue => widget.catalogue;
  @override
  VideoTitle get title => widget.title;
  @override
  String? get episodeKey => widget.playing ?? widget.episodeKey;
  @override
  void Function(Feature video, Duration from) get onPlay => widget.onPlay;

  bool get _isPlaying => widget.playing != null;

  @override
  void initState() {
    super.initState();
    unawaited(loadDetails());
  }

  @override
  void didUpdateWidget(PhoneTitlePage old) {
    super.didUpdateWidget(old);
    // The next episode, by itself: its season opens.
    if (old.playing == widget.playing || widget.playing == null) return;
    final now = allEpisodes
        .where((e) => catalogue.feature(title, e)?.key == widget.playing)
        .firstOrNull;
    if (now != null) season = seasons.indexOf(now.season);
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _isPlaying ? _name() : _top()),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverList.list(
              children: [..._actions(), ..._words()],
            ),
          ),
          if (people.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 6),
                child: PeopleRow(people, margin: 16, onTap: openAbout),
              ),
            ),
          SliverToBoxAdapter(child: _tools()),
          if (emptyText case final text?)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: TitleWait(text, waiting: waiting),
              ),
            ),
          if (episodes.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverLayoutBuilder(
                builder: (_, size) => SliverGrid.builder(
                  gridDelegate: EpisodeGrid(
                    size.crossAxisExtent,
                    pictured: pictured,
                    wanted: 150,
                  ).delegate,
                  itemCount: episodes.length,
                  itemBuilder: (_, index) => _episode(episodes[index]),
                ),
              ),
            ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 20)),
        ],
      );

  /// The picture is already above.
  Widget _name() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_title(22), const SizedBox(height: 6), _facts()],
        ),
      );

  Widget _top() => Stack(
        children: [
          Positioned.fill(
            child: switch (backdrop) {
              final backdrop? => Image(
                  image: KeptImage.wide(backdrop, 960),
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              null => const SizedBox.shrink(),
            },
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x660E1013), Tone.ground],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 60, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: _poster,
                    height: _poster * 1.5,
                    child: PosterImage(title, width: _poster),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [_title(26), const SizedBox(height: 8), _facts()],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: 6,
            left: 8,
            child: BackArrow(onTap: widget.onClose),
          ),
        ],
      );

  Widget _title(double size) => Text(
        title.name,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: size,
          height: 1.15,
          fontWeight: FontWeight.w700,
        ),
      );

  Widget _facts() => Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (rating case final rating?) RatingTag(rating.value),
          if (summary.isNotEmpty)
            Text(
              summary,
              style: TextStyle(fontSize: 15, color: Tone.accent),
            ),
        ],
      );

  /// What starts the video stands out; the rest is under it.
  List<Widget> _actions() {
    final shown = [
      for (final button in buttons)
        if (!_isPlaying || !button.plays) button,
    ];
    final main = shown.where((b) => b.plays).firstOrNull;
    return [
      const SizedBox(height: 16),
      if (main != null)
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: main.run,
            icon: Icon(main.icon),
            label: Text(main.label, style: const TextStyle(fontSize: 17)),
          ),
        ),
      for (final button in shown)
        if (button != main)
          InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(8),
            onTap: button.run,
            child: SizedBox(
              height: 46,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  Icon(button.icon, size: 23, color: Tone.soft),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      button.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          ),
    ];
  }

  /// The page scrolls: only the episodes under it shorten the story.
  List<Widget> _words() => [
        const SizedBox(height: 8),
        if (plot.isNotEmpty)
          LayoutBuilder(
            builder: (context, size) {
              final whole = measure(context, plot, _story, size.maxWidth);
              final cut = !isFilm && whole.lines > _storyLines;
              return GestureDetector(
                onTap: cut ? _toggleWhole : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plot,
                      maxLines: cut && !_whole ? _storyLines : null,
                      overflow: cut && !_whole ? TextOverflow.ellipsis : null,
                      style: _story,
                    ),
                    if (cut)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          _whole ? 'Lire moins' : 'Lire plus',
                          style: TextStyle(
                            fontSize: 15,
                            color: Tone.accent,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        if (facts != null && people.isEmpty) const TmdbNotice(),
      ];

  void _toggleWhole() => setState(() => _whole = !_whole);

  Widget _tools() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (allEpisodes.isNotEmpty)
              Pill(
                seasonName,
                opens: true,
                lit: false,
                onTap: () =>
                    chooseSeason((index) => setState(() => season = index)),
              ),
            if (videos.isNotEmpty)
              Pill(
                'Bandes-annonces',
                icon: Icons.smart_display_outlined,
                lit: false,
                onTap: openTrailers,
              ),
          ],
        ),
      );

  Widget _episode(Episode episode) => EpisodeTile(
        episode,
        pictured: pictured,
        watched: watchedOf(episode),
        lit: false,
        playing: _isPlaying &&
            catalogue.feature(title, episode)?.key == widget.playing,
        onTap: () => watch(episode),
        onOptions: () => showOptionsOf(episode),
      );
}
