import 'dart:async';

import '../core/catalogue.dart';
import '../core/library.dart';
import '../core/models/programme.dart';
import '../core/sync/now_playing.dart';
import '../core/sync/presence.dart';
import 'playback.dart';

/// Another device already plays from the source asked for here.
class Conflict {
  const Conflict({
    required this.there,
    required this.named,
    required this.wanted,
    required this.watch,
    required this.resume,
  });

  final Elsewhere there;

  /// False when what plays there is not for this profile.
  final bool named;

  /// The name of what was asked for here, or null when nothing was.
  final String? wanted;

  /// Stops the other device and plays [wanted] here.
  final void Function()? watch;

  /// Stops the other device and goes on here with what it played.
  final void Function()? resume;
}

/// Most subscriptions allow one picture at a time: before playing, asks the
/// account whether another device does, and stops when one takes over.
class OnePlace {
  OnePlace({
    required this._library,
    required this._catalogue,
    required this._playback,
    required this._presence,
    required this._channel,
    required this._video,
  }) {
    _playback.addListener(_follow);
    _presence.onTaken = _taken;
  }

  /// Going on elsewhere, a few seconds are heard twice rather than missed.
  static const _overlap = Duration(seconds: 5);

  final Library _library;
  final Catalogue _catalogue;
  final Playback _playback;
  final Presence _presence;
  final void Function(LibraryChannel, Programme? replay, Duration from) _channel;
  final void Function(Feature, Duration from) _video;

  void Function(Conflict conflict)? onConflict;

  /// The picture went to [device]; the last one brings it back here.
  void Function(String device, void Function() takeBack)? onTaken;

  /// The source this device already plays from.
  String? _held;
  Object? _shown;
  int _asked = 0;

  /// Nothing played elsewhere when Alpha opened: no need to ask twice.
  bool _alone = false;

  /// Plays with [play] now, or once the person agreed to stop the others. A
  /// [quiet] one asks nothing: it does not play then.
  void claim(
    String sourceId, {
    required String key,
    required String name,
    required void Function(Duration? at) play,
    bool quiet = false,
  }) {
    final asked = ++_asked;
    final alone = _alone;
    _alone = false;
    if (alone ||
        sourceId == _held ||
        !_presence.available ||
        !_presence.isLimited(sourceId)) {
      return play(null);
    }
    unawaited(() async {
      final others = await _presence.others();
      if (asked != _asked) return;
      final there = _on(sourceId, others).firstOrNull;
      if (there == null) return play(null);
      if (quiet) return;
      final same = there.what.key == key;
      final resume = same ? null : _resume(there);
      onConflict?.call(Conflict(
        there: there,
        named: same || resume != null || !(_library.picked || _library.guarded),
        wanted: name,
        watch: () => _takeOver(
          sourceId,
          () => play(same && there.what.kind != PlayingKind.live
              ? _place(there)
              : null),
        ),
        resume: resume,
      ));
    }());
  }

  /// When Alpha opens: true when something already plays elsewhere. [wanted]
  /// is read once the changes made elsewhere are here, with [upToDate].
  Future<bool> askAtStart(
    LibraryChannel? Function() wanted,
    Future<void> upToDate,
  ) async {
    if (!_presence.available) return false;
    final asked = ++_asked;
    final (others, _) = await (_presence.others(), upToDate).wait;
    if (asked != _asked) return true;
    final last = wanted();
    // Only for the channel that goes on at once: later, it is asked again.
    _alone = others.isEmpty && last != null;
    final there = others.where((o) => _resume(o) != null).firstOrNull;
    if (there == null) return false;
    final other = last != null && last.key != there.what.key ? last : null;
    onConflict?.call(Conflict(
      there: there,
      named: true,
      wanted: other?.name,
      watch: other == null
          ? null
          : () => _takeOver(
                other.sourceId,
                () => _channel(other, null, Duration.zero),
              ),
      resume: _resume(there),
    ));
    return true;
  }

  static Iterable<Elsewhere> _on(String sourceId, List<Elsewhere> others) =>
      others.where((o) => o.what.sourceId == sourceId);

  static Duration _place(Elsewhere there) =>
      there.at > _overlap ? there.at - _overlap : Duration.zero;

  void Function()? _resume(Elsewhere there) {
    final what = there.what;
    final void Function() play;
    switch (what.kind) {
      case PlayingKind.live || PlayingKind.replay:
        final item = _library.byKey(what.key);
        if (item == null) return null;
        final replay = what.kind == PlayingKind.live ? null : what.programme;
        play = () => _channel(
              item,
              replay,
              replay == null ? Duration.zero : _place(there),
            );
      case PlayingKind.video:
        final title = what.title;
        final video =
            title == null ? null : _catalogue.feature(title, what.episode);
        if (title == null || video == null) return null;
        if (_library.picked && _catalogue.titleOf(title.key) == null) {
          return null;
        }
        play = () {
          // The next episode is only known with the page of the series.
          if (what.episode != null) {
            unawaited(_catalogue.details(title).then((_) {}, onError: (_) {}));
          }
          _video(video, _place(there));
        };
    }
    return () => _takeOver(what.sourceId, play);
  }

  void _takeOver(String sourceId, void Function() play) {
    final asked = ++_asked;
    unawaited(() async {
      final others = await _presence.others();
      await _presence.stopOthers([
        for (final other in _on(sourceId, others)) other.session,
      ]);
      if (asked == _asked) play();
    }());
  }

  NowPlaying? _now() {
    final paused = _playback.paused;
    final at = _playback.position.value;
    if (_playback.feature case final video?) {
      return NowPlaying.video(video, at: at, paused: paused);
    }
    final item = _playback.current;
    if (item == null) return null;
    return NowPlaying.channel(
      item,
      onAir: _library.guide.onAir(item, DateTime.now().toUtc()),
      replay: _playback.replay,
      at: at,
      paused: paused,
    );
  }

  void _follow() {
    final sourceId =
        _playback.feature?.title.sourceId ?? _playback.current?.sourceId;
    final shown = sourceId == null
        ? null
        : (
            _playback.feature?.key ?? _playback.current?.key,
            _playback.replay?.start,
            _playback.paused,
          );
    if (shown == _shown) return;
    _shown = shown;
    _held = shown == null ? null : sourceId;
    shown == null ? unawaited(_presence.stopped()) : _presence.playing(_now);
  }

  void _taken(String device) {
    final (video, item, replay) =
        (_playback.feature, _playback.current, _playback.replay);
    final at = _playback.position.value;
    final sourceId = _held;
    if (video != null) _catalogue.watching.save();
    unawaited(_playback.leave());
    if (sourceId == null) return;
    onTaken?.call(
      device,
      () => _takeOver(
        sourceId,
        () => video != null
            ? _video(video, at)
            : _channel(item!, replay, replay == null ? Duration.zero : at),
      ),
    );
  }

  void dispose() {
    _asked++;
    _playback.removeListener(_follow);
    _presence.dispose();
  }
}
