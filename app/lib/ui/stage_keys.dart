import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/agenda.dart';
import '../core/library.dart';
import '../core/models/programme.dart';
import '../core/settings.dart';
import '../playback/playback.dart';
import '../playback/viewing.dart';
import 'layers/band_layer.dart';
import 'press.dart';

enum StageLayer {
  none,
  band,
  channels,
  home,
  tv,
  guide,
  search,
  catalogue,
  reminders,
  history;

  /// True where the picture is: elsewhere, nothing plays. The search is over
  /// the page it was opened on, and changes nothing there.
  bool get showsPicture => switch (this) {
        none || band || channels || home || tv || guide || search => true,
        catalogue || reminders || history => false,
      };

  /// The same on a phone, where it is above the list of the channels.
  bool get showsPictureOnPhone => this != search && showsPicture;
}

/// What the keyboard and the remote do, once the open layer had its turn.
mixin StageKeys<T extends StatefulWidget> on State<T> {
  final _ok = Press();
  final _down = Press();

  Viewing get viewing;
  StageLayer get layer;
  Plan? get reminder;

  /// True while there is nothing to watch, only what to do first.
  bool get empty;

  void open(StageLayer next);
  void openBand(BandRow row);
  void back();
  void search();
  void stop();
  VoidCallback? beside(int step);
  void zap(int step);
  void play(LibraryChannel item, [Programme? replay]);
  void changeVolume(int step);
  void showInfos({bool mouse = false});
  void watchReminder();
  void type(int digit);
  Future<void> toggleFullscreen();

  /// Receives what the open layer did not use.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    // Nothing to play yet: the keys belong to the buttons of the welcome page.
    if (empty && key != LogicalKeyboardKey.f11) {
      return KeyEventResult.ignored;
    }
    final bare = layer == StageLayer.none;
    if (bare && Press.isOk(key)) {
      return _ok.handle(
        event,
        // Nothing came: the only button on the screen is "try again".
        short: () => _failed
            ? unawaited(viewing.playback.retry())
            : openBand(_first),
        long: () => openBand(BandRow.actions),
      );
    }
    if (bare && key == LogicalKeyboardKey.arrowDown) {
      return _down.handle(
        event,
        short: () => _onBareKey(key),
        long: search,
      );
    }
    // Holding the key goes on moving.
    if (bare && event is KeyRepeatEvent && _moves(key)) return _onSeekKey(key);
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final digit = int.tryParse(event.character ?? '');
    switch (key) {
      case LogicalKeyboardKey.f11:
        unawaited(toggleFullscreen());
      case LogicalKeyboardKey.escape || LogicalKeyboardKey.goBack:
        back();
      case LogicalKeyboardKey.keyG || LogicalKeyboardKey.guide:
        open(layer == StageLayer.guide ? StageLayer.none : StageLayer.guide);
      case LogicalKeyboardKey.keyH || LogicalKeyboardKey.browserHome:
        open(StageLayer.home);
      case LogicalKeyboardKey.keyR || LogicalKeyboardKey.slash:
        search();
      case LogicalKeyboardKey.keyL:
        open(StageLayer.reminders);
      case LogicalKeyboardKey.keyS:
        unawaited(viewing.playback.toggleMute());
        showInfos();
      case LogicalKeyboardKey.space ||
              LogicalKeyboardKey.mediaPlayPause ||
              LogicalKeyboardKey.mediaPlay
          when _failed:
        unawaited(viewing.playback.retry());
      // The two keys of some remotes: each does only what it says.
      case LogicalKeyboardKey.mediaPlay when !viewing.playback.paused:
      case LogicalKeyboardKey.mediaPause when viewing.playback.paused:
        showInfos();
      case LogicalKeyboardKey.space ||
            LogicalKeyboardKey.mediaPlayPause ||
            LogicalKeyboardKey.mediaPlay ||
            LogicalKeyboardKey.mediaPause:
        unawaited(viewing.playback.togglePause());
        showInfos();
      case LogicalKeyboardKey.mediaStop:
        stop();
      case LogicalKeyboardKey.mediaTrackNext:
        beside(1)?.call();
      case LogicalKeyboardKey.mediaTrackPrevious:
        beside(-1)?.call();
      case LogicalKeyboardKey.numpadAdd || LogicalKeyboardKey.add:
        changeVolume(5);
      case LogicalKeyboardKey.numpadSubtract || LogicalKeyboardKey.minus:
        changeVolume(-5);
      case LogicalKeyboardKey.keyO when reminder != null:
        watchReminder();
      case _ when !bare:
        return KeyEventResult.ignored;
      case _ when digit != null:
        type(digit);
      default:
        return _onBareKey(key);
    }
    return KeyEventResult.handled;
  }

  bool get _failed => viewing.playback.status == PlaybackStatus.failed;

  /// The channels first; a video has none, it opens on its buttons.
  BandRow get _first => viewing.playback.feature == null
      ? BandRow.channels
      : BandRow.transport;

  /// The arrows move in a film. A replay is a channel: they do there what they
  /// do live, and moving is for the band and the keys made for it.
  bool _moves(LogicalKeyboardKey key) => switch (key) {
        LogicalKeyboardKey.arrowLeft ||
        LogicalKeyboardKey.arrowRight =>
          viewing.playback.feature != null,
        LogicalKeyboardKey.mediaRewind => true,
        LogicalKeyboardKey.mediaFastForward => viewing.playback.canSeek,
        _ => false,
      };

  KeyEventResult _onSeekKey(LogicalKeyboardKey key) {
    final way = switch (key) {
      LogicalKeyboardKey.arrowLeft || LogicalKeyboardKey.mediaRewind => -1,
      LogicalKeyboardKey.arrowRight || LogicalKeyboardKey.mediaFastForward => 1,
      _ => 0,
    };
    if (way == 0) return KeyEventResult.ignored;
    viewing.seekBy(viewing.step * way);
    showInfos();
    return KeyEventResult.handled;
  }

  KeyEventResult _onBareKey(LogicalKeyboardKey key) {
    if (_moves(key)) return _onSeekKey(key);
    final zaps = viewing.playback.feature == null
        ? viewing.library.settings[Setting.arrows]
        : 0;
    switch (key) {
      case LogicalKeyboardKey.arrowUp ||
              LogicalKeyboardKey.arrowDown when zaps == 0:
        openBand(_first);
      case LogicalKeyboardKey.arrowUp:
        zap(zaps == 1 ? 1 : -1);
      case LogicalKeyboardKey.arrowDown:
        zap(zaps == 1 ? -1 : 1);
      case LogicalKeyboardKey.pageUp || LogicalKeyboardKey.channelUp:
        zap(1);
      case LogicalKeyboardKey.pageDown || LogicalKeyboardKey.channelDown:
        zap(-1);
      case LogicalKeyboardKey.arrowLeft:
        open(StageLayer.channels);
      case LogicalKeyboardKey.arrowRight:
        if (viewing.library.previousChannel case final item?) play(item);
      case LogicalKeyboardKey.keyM || LogicalKeyboardKey.contextMenu:
        openBand(BandRow.actions);
      case LogicalKeyboardKey.keyI:
        showInfos();
      case LogicalKeyboardKey.keyF:
        if (viewing.playback.current case final item?) viewing.library.toggleFavourite(item);
        showInfos();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }
}
