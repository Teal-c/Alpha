import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/around.dart';
import '../../core/catalogue.dart';
import '../alpha_theme.dart';
import '../opened_title.dart';
import '../press.dart';
import '../widgets/episode_grid.dart';
import '../widgets/episode_tile.dart';
import '../widgets/kept_image.dart';
import '../widgets/pane.dart';
import '../widgets/people_row.dart';
import '../widgets/poster.dart';
import '../widgets/rating_tag.dart';
import '../widgets/slide_to.dart';
import '../widgets/title_fit.dart';
import '../widgets/title_widgets.dart';

/// The buttons are on the left, the others one under the other beside them.
enum _Zone { buttons, people, tools, episodes }

enum _Tool { about, season, trailers }

/// Everything about a film or a series, and where to go on from. The buttons
/// under the poster; beside them the story, who plays, and the episodes.
class TitlePage extends StatefulWidget {
  const TitlePage({
    super.key,
    required this.catalogue,
    required this.title,
    this.episodeKey,
    required this.onPlay,
    required this.onClose,
  });

  final Catalogue catalogue;
  final VideoTitle title;

  /// The episode to show first, instead of the one to go on with.
  final String? episodeKey;
  final void Function(Feature video, Duration from) onPlay;
  final VoidCallback onClose;

  @override
  State<TitlePage> createState() => _TitlePageState();
}

class _TitlePageState extends State<TitlePage> with OpenedTitle {
  static const _posterWidth = 226.0;
  static const _posterLeast = 240.0;
  static const _buttonHeight = 52.0;
  static const _underPoster = 14.0;

  final _keys = FocusNode(debugLabel: 'title');
  final _rows = ScrollController();
  final _side = ScrollController();
  final _press = Press();
  _Zone _zone = _Zone.buttons;
  int _button = 0;
  int _person = 0;
  _Tool _tool = _Tool.season;
  int _episode = 0;

  /// The story is longer than its room.
  bool _cut = false;
  EpisodeGrid _grid = EpisodeGrid(800, pictured: true);

  @override
  Catalogue get catalogue => widget.catalogue;
  @override
  VideoTitle get title => widget.title;
  @override
  String? get episodeKey => widget.episodeKey;
  @override
  void Function(Feature video, Duration from) get onPlay => widget.onPlay;

  /// Under the story.
  List<({_Tool tool, String label, IconData? icon, VoidCallback run})>
      get _tools => [
            if (_cut)
              (
                tool: _Tool.about,
                label: 'Lire plus',
                icon: null,
                run: openAbout,
              ),
            if (allEpisodes.isNotEmpty)
              (
                tool: _Tool.season,
                label: seasonName,
                icon: null,
                run: () => chooseSeason(_openSeason),
              ),
            if (videos.isNotEmpty)
              (
                tool: _Tool.trailers,
                label: 'Bandes-annonces',
                icon: Icons.smart_display_outlined,
                run: openTrailers,
              ),
          ];

  /// The others may come or go around the chosen one.
  int get _toolPlace {
    final place = _tools.indexWhere((t) => t.tool == _tool);
    return place < 0 ? 0 : place;
  }

  /// What there is beside the buttons, from top to bottom.
  List<_Zone> get _beside => [
        if (people.isNotEmpty) _Zone.people,
        if (_tools.isNotEmpty) _Zone.tools,
        if (episodes.isNotEmpty) _Zone.episodes,
      ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _keys.requestFocus();
    });
    unawaited(loadDetails());
  }

  @override
  void dispose() {
    _keys.dispose();
    _rows.dispose();
    _side.dispose();
    super.dispose();
  }

  @override
  void onEpisode(Episode next, {required bool asked}) {
    if (asked) _zone = _Zone.episodes;
    _episode = episodes.indexOf(next);
    _revealOnceLaidOut();
  }

  @override
  void onForgotten() => _button = 0;

  @override
  void onRenewed(List<Episode> before) {
    final id = before.elementAtOrNull(_episode)?.id;
    final place = episodes.indexWhere((e) => e.id == id);
    _episode = place < 0 ? 0 : place;
    if (episodes.isEmpty) _zone = _Zone.buttons;
    _revealOnceLaidOut();
  }

  /// The options of the chosen episode, or of the open season.
  void _showOptions() => showOptionsOf(
        _zone == _Zone.episodes ? episodes.elementAtOrNull(_episode) : null,
      );

  void _choose() {
    switch (_zone) {
      case _Zone.buttons:
        final buttons = this.buttons;
        buttons[_button.clamp(0, buttons.length - 1)].run();
      case _Zone.tools:
        _tools.elementAtOrNull(_toolPlace)?.run();
      case _Zone.people:
        openAbout();
      case _Zone.episodes:
        if (episodes.elementAtOrNull(_episode) case final e?) watch(e);
    }
  }

  /// Up and Down, beside the buttons.
  void _moveRow(int step, bool held) {
    if (_zone == _Zone.episodes) {
      final columns = _grid.columns;
      final row = _episode ~/ columns;
      if (row + step >= 0) {
        final rows = (episodes.length / columns).ceil();
        final next = around(row, step, rows, held: held);
        // The last row may be shorter.
        return _toEpisode(
          min(next * columns + _episode % columns, episodes.length - 1),
        );
      }
    }
    final beside = _beside;
    final place = beside.indexOf(_zone) + step;
    if (place >= 0 && place < beside.length) {
      setState(() => _zone = beside[place]);
    }
  }

  /// Left and Right, beside the buttons. The first one of a row leads back to
  /// them.
  void _moveInRow(int step, bool held) {
    final first = switch (_zone) {
      _Zone.buttons => true,
      _Zone.people => _person == 0,
      _Zone.tools => _toolPlace == 0,
      _Zone.episodes => _episode % _grid.columns == 0,
    };
    if (step < 0 && first) return setState(() => _zone = _Zone.buttons);
    switch (_zone) {
      case _Zone.buttons:
        break;
      case _Zone.people:
        setState(
          () => _person = around(_person, step, people.length, held: held),
        );
      case _Zone.tools:
        final tools = _tools;
        if (tools.isEmpty) return;
        setState(
          () => _tool =
              tools[around(_toolPlace, step, tools.length, held: held)].tool,
        );
      case _Zone.episodes:
        _toEpisode(around(_episode, step, episodes.length, held: held));
    }
  }

  void _toEpisode(int index) {
    setState(() => _episode = index);
    _rows.slideTo(_offset);
  }

  /// From the buttons to what is beside them: the episodes, or the trailers of
  /// a film.
  void _toRight() {
    if (_beside.lastOrNull case final zone?) setState(() => _zone = zone);
  }

  /// The row of the chosen episode in the middle of the grid.
  double get _offset => ((_episode ~/ _grid.columns + 0.5) * _grid.rowHeight -
          _rows.position.viewportDimension / 2)
      .clamp(0, _rows.position.maxScrollExtent);

  /// Another season has another length.
  void _revealOnceLaidOut() =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _rows.hasClients) _rows.jumpTo(_offset);
      });

  void _openSeason(int place) {
    setState(() {
      _zone = _Zone.episodes;
      if (place != season) _episode = 0;
      season = place;
    });
    _revealOnceLaidOut();
  }

  void _moveButton(int step, bool held) {
    final count = buttons.length;
    setState(
      () => _button =
          around(_button.clamp(0, count - 1), step, count, held: held),
    );
    _side.slideTo(
      (_button + 0.5) * _buttonHeight - _side.position.viewportDimension / 2,
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (Press.isOk(key)) {
      return _press.handle(event, short: _choose, long: _showOptions);
    }
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final held = event is KeyRepeatEvent;
    if (Press.isBack(key)) {
      if (event is KeyDownEvent) widget.onClose();
    } else if (key == LogicalKeyboardKey.keyM ||
        key == LogicalKeyboardKey.contextMenu) {
      _showOptions();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _moveInRow(-1, held);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _zone == _Zone.buttons ? _toRight() : _moveInRow(1, held);
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final step = key == LogicalKeyboardKey.arrowDown ? 1 : -1;
      _zone == _Zone.buttons ? _moveButton(step, held) : _moveRow(step, held);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: _keys,
        onKeyEvent: _onKey,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (backdrop case final backdrop?)
              Image(
                // Under the text and dimmed: no need for all its pixels.
                image: KeptImage.wide(backdrop, 1280),
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Tone.ground, Color(0xE00E1013)],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(84, 40, 56, 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: _posterWidth, child: _posterAndButtons()),
                  const SizedBox(width: 40),
                  Expanded(child: LayoutBuilder(builder: _text)),
                ],
              ),
            ),
            Positioned(
              top: 42,
              left: 20,
              child: BackArrow(onTap: widget.onClose),
            ),
          ],
        ),
      );

  /// The poster gives some of its height to the buttons, so that all of them
  /// are seen.
  Widget _posterAndButtons() => LayoutBuilder(
        builder: (_, room) => _column(
          (room.maxHeight - _underPoster - buttons.length * _buttonHeight)
              .clamp(_posterLeast, _posterWidth * 1.5),
        ),
      );

  Widget _column(double posterHeight) {
    final buttons = this.buttons;
    final chosen = _button.clamp(0, buttons.length - 1);
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: posterHeight / 1.5,
            height: posterHeight,
            child: PosterImage(title, width: _posterWidth),
          ),
        ),
        const SizedBox(height: _underPoster),
        // A tablet that lies has less height than a television.
        Expanded(
          child: SingleChildScrollView(
            controller: _side,
            child: Column(
              children: [
                for (final (index, button) in buttons.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Pill(
                      button.label,
                      icon: button.icon,
                      width: _posterWidth,
                      lit: _zone == _Zone.buttons && index == chosen,
                      onTap: button.run,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const _factsHeight = 34.0;
  static const _space = 14.0;
  static const _pillHeight = 44.0;

  /// The story takes the room that the rest leaves: whole if it can.
  int _storyLines(BuildContext context, BoxConstraints size) {
    if (plot.isEmpty) {
      _cut = false;
      return 0;
    }
    final name = measure(
      context,
      title.name,
      nameStyle,
      size.maxWidth,
      maxLines: 2,
    );
    final whole = measure(context, plot, storyStyle, size.maxWidth);
    final room = size.maxHeight -
        name.height -
        8 -
        _factsHeight -
        _space -
        (people.isEmpty ? 0 : PeopleRow.height + _space) -
        (episodes.isEmpty ? 0 : _grid.heightOf(episodes.length) + 8);
    const tools = _pillHeight + _space;
    final others = allEpisodes.isNotEmpty || videos.isNotEmpty;
    var fit = fitStory(whole, others ? room - tools : room);
    // "Lire plus" needs its own room.
    if (fit.cut && !others) fit = fitStory(whole, room - tools);
    _cut = fit.cut;
    return fit.lines;
  }

  Widget _text(BuildContext context, BoxConstraints size) {
    _grid = EpisodeGrid(size.maxWidth, pictured: pictured);
    final lines = _storyLines(context, size);
    final tools = _tools;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: nameStyle,
        ),
        const SizedBox(height: 8),
        SizedBox(height: _factsHeight, child: _facts()),
        if (lines > 0) ...[
          const SizedBox(height: _space),
          Text(
            plot,
            maxLines: lines,
            overflow: TextOverflow.ellipsis,
            style: storyStyle,
          ),
        ],
        if (people.isNotEmpty) ...[
          const SizedBox(height: _space),
          PeopleRow(
            people,
            selected: _zone == _Zone.people ? _person : null,
            onTap: openAbout,
          ),
        ],
        if (tools.isNotEmpty) ...[
          const SizedBox(height: _space),
          Row(
            children: [
              for (final (index, tool) in tools.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Pill(
                    tool.label,
                    icon: tool.icon,
                    opens: tool.tool == _Tool.season,
                    lit: _zone == _Zone.tools && index == _toolPlace,
                    onTap: tool.run,
                  ),
                ),
            ],
          ),
        ],
        if (emptyText case final text?)
          Expanded(child: TitleWait(text, waiting: waiting)),
        if (episodes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Expanded(child: _episodes()),
        ],
      ],
    );
  }

  Widget _facts() => Row(
        children: [
          if (rating case final rating?) ...[
            RatingTag(rating.value, from: rating.from),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Text(
              summary,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, color: Tone.accent),
            ),
          ),
        ],
      );

  Widget _episodes() {
    final episodes = this.episodes;
    return GridView.builder(
      controller: _rows,
      padding: const EdgeInsets.all(EpisodeGrid.around),
      gridDelegate: _grid.delegate,
      itemCount: episodes.length,
      itemBuilder: (_, index) {
        final episode = episodes[index];
        return EpisodeTile(
          episode,
          pictured: pictured,
          watched: watchedOf(episode),
          lit: _zone == _Zone.episodes && index == _episode,
          onTap: () => watch(episode),
          onOptions: () => showOptionsOf(episode),
        );
      },
    );
  }
}
