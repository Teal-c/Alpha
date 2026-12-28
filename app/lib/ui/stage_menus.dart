import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/device/android_device.dart';
import '../core/library.dart';
import '../playback/playback.dart';
import '../playback/viewing.dart';
import 'layers/band_tiles.dart';
import 'messages.dart';
import 'options/playback_options.dart';
import 'widgets/main_menu.dart';

/// Closes the application.
Future<void> quit(Viewing viewing) async {
  if (!Platform.isAndroid) {
    await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
    return;
  }
  await viewing.keepAll();
  await viewing.playback.stop();
  await viewing.leaveAccount();
  await androidChannel.invokeMethod<void>('quit');
}

enum MenuPage { home, tv, guide, films, series, mine, history, reminders }

/// The same menu on every page, [here] being the one shown.
List<MenuEntry> mainMenu(
  MenuPage here, {
  required bool videos,
  required bool guarded,
  required ValueChanged<MenuPage> onPage,
  required VoidCallback onSearch,
  required VoidCallback onSettings,
  required VoidCallback? onProfiles,
  required VoidCallback? onUpdate,
  required VoidCallback onQuit,
  required VoidCallback? onFullscreen,
}) {
  MenuEntry page(MenuPage page, IconData icon, String label) =>
      (icon: icon, label: label, here: page == here, run: () => onPage(page));
  MenuEntry link(IconData icon, String label, VoidCallback run) =>
      (icon: icon, label: label, here: false, run: run);
  return [
    link(Icons.search_rounded, 'Rechercher', onSearch),
    page(MenuPage.home, Icons.home_outlined, 'Accueil'),
    page(MenuPage.tv, Icons.live_tv_rounded, 'TV'),
    page(MenuPage.guide, Icons.view_timeline_outlined, 'Programme'),
    if (videos) ...[
      page(MenuPage.films, Icons.movie_outlined, 'Films'),
      page(MenuPage.series, Icons.video_library_outlined, 'Séries'),
      page(MenuPage.mine, Icons.bookmark_outline_rounded, 'Ma liste'),
      page(MenuPage.history, Icons.history_rounded, 'Historique'),
    ],
    if (!guarded)
      page(
        MenuPage.reminders,
        Icons.notifications_none_rounded,
        'Rappels',
      ),
    if (onProfiles != null)
      link(Icons.switch_account_outlined, 'Changer de profil', onProfiles),
    link(Icons.settings_outlined, 'Réglages', onSettings),
    if (onUpdate != null && !guarded)
      link(Icons.system_update_alt_rounded, 'Mettre à jour', onUpdate),
    if (onFullscreen != null)
      link(Icons.fullscreen_rounded, 'Plein écran', onFullscreen),
    link(Icons.power_settings_new_rounded, 'Quitter', onQuit),
  ];
}

/// The options of what plays, the most useful first.
List<QuickAction> quickMenu(
  BuildContext context, {
  required Library library,
  required Playback playback,
  required VoidCallback onSearch,
  required VoidCallback onSettings,
}) {
  final item = playback.current;
  final favourite = item != null && library.isFavourite(item);
  QuickAction action(
    IconData icon,
    String label,
    VoidCallback run, [
    String value = '',
  ]) =>
      (icon: icon, label: label, value: value, run: run);
  return [
    action(
      Icons.audiotrack_rounded,
      'Audio',
      () => showAudio(context, playback),
      '${playback.audioTracks.length}',
    ),
    action(
      Icons.subtitles_outlined,
      'Sous-titres',
      () => showSubtitles(context, playback),
      playback.subtitle == null ? 'Non' : 'Oui',
    ),
    action(
      Icons.aspect_ratio_rounded,
      'Format',
      () => showFormat(context, playback),
      formatNames[playback.format]!,
    ),
    if (item != null)
      action(
        favourite ? Icons.star_rounded : Icons.star_outline_rounded,
        'Favori',
        () => library.toggleFavourite(item),
        favourite ? 'Oui' : 'Non',
      ),
    if (playback.canSeek)
      action(
        Icons.speed_rounded,
        'Vitesse',
        () => showSpeed(context, playback),
        '× ${speedName(playback.speed)}',
      ),
    action(
      Icons.volume_up_rounded,
      'Volume',
      () => showVolume(context, playback, library.rememberVolume),
      playback.muted ? 'Coupé' : '${playback.volume.round()} %',
    ),
    action(
      Icons.sync_alt_rounded,
      'Décalage son',
      () => showSoundDelay(context, playback),
      '${playback.soundDelay} ms',
    ),
    action(
      Icons.bedtime_outlined,
      'Minuterie',
      () => showSleep(context, playback),
      switch (playback.sleepAt) { null => 'Non', final time => clock(time) },
    ),
    action(Icons.search_rounded, 'Rechercher', onSearch),
    action(Icons.settings_outlined, 'Réglages', onSettings),
  ];
}
