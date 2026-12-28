import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../../playback/viewing.dart';
import '../layers/history_layer.dart';
import '../layers/reminders_layer.dart';
import '../layers/search_layer.dart';
import '../options/channel_options.dart';
import '../stage_keys.dart';
import '../stage_menus.dart';
import 'phone_home.dart';
import 'phone_title_page.dart';
import 'phone_titles.dart';
import 'phone_tv.dart';

/// The page of [layer], as a phone shows it.
class PhonePages extends StatelessWidget {
  const PhonePages({
    super.key,
    required this.layer,
    required this.viewing,
    required this.actions,
    required this.now,
    required this.title,
    required this.episodeKey,
    required this.programmes,
    required this.onProgrammes,
    required this.onPlay,
    required this.onPicture,
    required this.onChannels,
    required this.onTitle,
    required this.onWatched,
    required this.onCloseTitle,
    required this.onClose,
  });

  final StageLayer layer;
  final Viewing viewing;
  final ChannelActions actions;
  final DateTime now;

  /// The title whose page is open in the catalogue, and its episode.
  final VideoTitle? title;
  final String? episodeKey;

  /// The second tab of the channels.
  final bool programmes;
  final ValueChanged<bool> onProgrammes;
  final ValueChanged<LibraryChannel> onPlay;
  final VoidCallback onPicture;
  final VoidCallback onChannels;
  final ValueChanged<VideoTitle> onTitle;
  final void Function(VideoTitle title, String? episodeKey) onWatched;
  final VoidCallback onCloseTitle;
  final VoidCallback onClose;

  /// The page of the menu this is, for the bar.
  static MenuPage? menuOf(StageLayer layer, Viewing viewing) {
    MenuPage of(TitleKind kind) =>
        kind == TitleKind.film ? MenuPage.films : MenuPage.series;
    return switch (layer) {
      StageLayer.home => MenuPage.home,
      StageLayer.tv => MenuPage.tv,
      StageLayer.history => MenuPage.history,
      StageLayer.reminders => MenuPage.reminders,
      StageLayer.catalogue when viewing.catalogue.mine => MenuPage.mine,
      StageLayer.catalogue => of(viewing.catalogue.kind),
      StageLayer.none => switch (viewing.playback.feature) {
          final video? => of(video.title.kind),
          null => null,
        },
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final playback = viewing.playback;
    final catalogue = viewing.catalogue;
    return switch (layer) {
      StageLayer.home => PhoneHome(
          actions: actions,
          catalogue: catalogue,
          playback: playback,
          now: now,
          onPlay: onPlay,
          onTitle: onTitle,
          onChannels: onChannels,
          onPicture: onPicture,
        ),
      StageLayer.tv => PhoneTv(
          actions: actions,
          current: playback.current,
          replay: playback.replay,
          now: now,
          programmes: programmes,
          onProgrammes: onProgrammes,
          onPlay: onPlay,
        ),
      StageLayer.search => SearchLayer(
          actions: actions,
          catalogue: catalogue,
          onTitle: onTitle,
          onClose: onClose,
        ),
      StageLayer.history => HistoryLayer(
          catalogue: catalogue,
          menu: const [],
          onOpen: onWatched,
          onClose: onClose,
        ),
      StageLayer.reminders => RemindersLayer(
          library: actions.library,
          agenda: actions.agenda,
          menu: const [],
          onClose: onClose,
        ),
      StageLayer.catalogue => switch (title) {
          null => PhoneTitles(
              catalogue: catalogue,
              onTitle: onTitle,
              onSearch: actions.search,
            ),
          final title => PhoneTitlePage(
              key: ValueKey(title.key),
              catalogue: catalogue,
              title: title,
              episodeKey: episodeKey,
              onPlay: viewing.watchVideo,
              onClose: onCloseTitle,
            ),
        },
      _ => switch (playback.feature) {
          final video? => PhoneTitlePage(
              key: ValueKey(('playing', video.title.key)),
              catalogue: catalogue,
              title: video.title,
              playing: video.key,
              onPlay: viewing.watchVideo,
              onClose: onClose,
            ),
          null => const SizedBox.shrink(),
        },
    };
  }
}
