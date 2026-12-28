import 'dart:io';

import 'package:flutter/widgets.dart';

import 'android_trailer_view.dart';
import 'windows_trailer_view.dart';

/// What the player of YouTube says. [refused]: this video only plays on
/// YouTube, or is gone.
enum TrailerEvent { playing, ended, refused, unreachable }

/// A small browser with the player of YouTube in it, whatever the platform.
abstract class TrailerView {
  /// Linux has none yet: the trailers are not proposed there.
  static final bool available = Platform.isAndroid || Platform.isWindows;

  static TrailerView? create(void Function(TrailerEvent) onEvent) =>
      Platform.isAndroid
          ? AndroidTrailerView(onEvent)
          : Platform.isWindows
              ? WindowsTrailerView(onEvent)
              : null;

  /// Throws when this device has no browser to lend.
  Future<void> open(String id);
  Future<void> toggle();
  Future<void> seek(int seconds);
  Future<void> close();

  /// Once [open] has ended.
  Widget build(BuildContext context);
}

TrailerEvent? trailerEventOf(Object? word) =>
    TrailerEvent.values.where((e) => e.name == word).firstOrNull;
