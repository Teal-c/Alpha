import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/languages.dart';
import '../core/library.dart';
import '../core/live/feed.dart';
import '../core/live/live_relay.dart';
import '../core/models/programme.dart';
import '../core/models/video_title.dart';
import '../core/sources/catchup_url.dart';

enum PlaybackStatus { idle, opening, playing, failed }

enum PictureFormat { fit, fill, stretch, wide, classic }

/// Plays one thing at a time: a channel, a past programme or a video.
class Playback extends ChangeNotifier {
  Playback() {
    _subscriptions = [
      _player.stream.position.listen((value) {
        // Late events of the previous stream must not count as a start.
        if (_switching || value <= Duration.zero) return;
        _started();
        if (_target != null) return;
        position.value = _base + Duration(seconds: value.inSeconds);
        if (replay != null) _replayMoves();
      }),
      _player.stream.completed.listen((completed) {
        if (completed && !_switching && !_hasNext) _interrupted();
      }),
      _player.stream.buffering.listen((value) {
        if (value == buffering) return;
        buffering = value;
        notifyListeners();
      }),
      _player.stream.playlist.listen((list) {
        if (!_switching && !_hasNext) _queueAgain();
      }),
      _player.stream.tracks.listen((_) {
        _preferWhole();
        notifyListeners();
      }),
      _player.stream.track.listen((_) => notifyListeners()),
      _player.stream.log.listen((line) {
        // Only the number: the rest may hold the stream URL.
        final answer = _httpError.firstMatch(line.text)?.group(1);
        if (answer == null) return;
        refusal = int.parse(answer);
        debugPrint('Lecture refusée : $refusal');
      }),
      // The message holds the stream URL, so the password: never show it.
      _player.stream.error.listen((message) {
        if (!message.startsWith('Failed to open')) return;
        // Hanging up on the try before makes it fail: that is no refusal.
        if (_relay.isLeftBehind(message)) return;
        // The next call of a channel failed: try once more, from the start.
        final wasLive = _queued != null && status == PlaybackStatus.playing;
        wasLive ? _interrupted() : _refused();
      }),
    ];
    if (_player.platform case final NativePlayer native) {
      if (Platform.isAndroid) {
        unawaited(native.setProperty('ao', _soundOutputs));
        // As before: Android and the television do the rest.
        unawaited(native.setProperty('audio-channels', 'stereo'));
        // Never read with getProperty while playing: the player may be waiting
        // for the screen, and the screen for the answer.
        unawaited(native.observeProperty('current-ao', (value) async {
          if (value.isNotEmpty) debugPrint('Son : $value');
        }));
      }
      // Chosen by the player itself, after the preferred languages.
      unawaited(native.observeProperty('current-tracks/audio/id', (id) async {
        if (id == _soundTrack) return;
        _soundTrack = id;
        notifyListeners();
      }));
      unawaited(native.observeProperty('current-tracks/sub/id', (id) async {
        if (id == _subtitleTrack) return;
        _subtitleTrack = id;
        _preferWhole();
        notifyListeners();
      }));
      unawaited(native.observeProperty('paused-for-cache', (value) async {
        // Told several times a second: only the change counts.
        final waits = value == 'yes';
        if (waits == _waiting) return;
        _waiting = waits;
        final playing = status == PlaybackStatus.playing && !_switching;
        if (waits && playing && _sinceJump.elapsed > _settling) _starved();
      }));
    }
  }

  /// The first one follows the real delay of the sound, which reaches half a
  /// second when a box encodes it for the television. The other one, chosen by
  /// media_kit, only asks for it when it opens.
  static const _soundOutputs = 'audiotrack,opensles';

  static const _startLimit = Duration(seconds: 20);

  /// A server may need a long while to bring out a past programme. The player
  /// would hang up after five seconds of silence.
  static const _pastLimit = Duration(seconds: 60);

  /// No new try of a past programme after this.
  static const _patience = Duration(seconds: 90);

  /// Filling up after a start or a jump is no shortage.
  static const _settling = Duration(seconds: 2);

  /// Seconds before calling again after a refusal: the server may still count
  /// the connection that was just closed, here or on another device.
  static const _pauses = [1, 2, 3, 5, 10, 15, 30];

  /// Tries made before saying that nothing answers. A live channel goes on
  /// being called after that, for about a quarter of an hour.
  static const _quietTries = 3;
  static const _mostTries = 32;

  static const _pastTries = 4;

  /// A replay cut before this is a refusal.
  static const _firstSeconds = Duration(seconds: 10);

  /// Guides and replays do not end at the same second.
  static const _nearEnd = Duration(minutes: 2);

  /// Asked again before a cut: servers do not start at the very second.
  static const _margin = Duration(seconds: 10);
  static final _httpError = RegExp(r'HTTP error (\d{3})');

  /// A live stream that ends sooner than this is not opened again by itself.
  static const _shortest = Duration(seconds: 4);

  /// Several presses in a row make a single jump.
  static const _seekPause = Duration(milliseconds: 450);

  /// What is gathered before going on after a wait. Too little, and the next
  /// one comes at once; longer each time it happens again.
  static const _refills = [5, 8, 12];

  /// Seconds of silence before the player hangs up. The relay calls the server
  /// again by itself, for a little less than the second one.
  static const _silence = 5;
  static const _relaySilence = 30;

  /// The same for a past programme or a video, slower to come out.
  static const _fileSilence = 110;

  /// A past programme is a file: to know its length, the player would open its
  /// end on a second connection, which many subscriptions refuse.
  static const _oneConnection = 'seekable=0';

  final Player _player = Player(
    // 20 s ahead of a 4K channel.
    configuration: const PlayerConfiguration(
      bufferSize: 64 * 1024 * 1024,
      logLevel: MPVLogLevel.warn,
    ),
  );
  late final VideoController video = VideoController(_player);
  late final List<StreamSubscription<Object?>> _subscriptions;
  Timer? _limit;
  Timer? _again;
  int _tries = 0;

  /// The address that worked for the replays of each source.
  final Map<String, int> _known = {};
  int _address = 0;

  /// Addresses the server did not know, for this programme.
  int _wrong = 0;
  final Stopwatch _asking = Stopwatch();

  /// How far the replay went before its last cut.
  Duration _furthest = Duration.zero;
  Timer? _seekTimer;
  Timer? _sleepTimer;
  bool _retried = false;

  /// Calls a server that hangs up again, while the reserve plays, for a channel
  /// as for a past programme or a video. Not for HLS, made of many calls already.
  final LiveRelay _relay = LiveRelay();

  /// A live HLS stream waiting behind itself: opened while the reserve plays,
  /// it takes over when the server ends the first one.
  Media? _queued;
  final Stopwatch _sinceQueued = Stopwatch();

  /// The tracks that play, as the player tells them. Null before it does, and
  /// without subtitles.
  String? _soundTrack;
  String? _subtitleTrack;
  bool _prefersSound = false;
  bool _prefersSubtitles = false;

  /// The channel, film or series that was last opened, and whether the person
  /// chose its tracks.
  String? _tracksOf;
  bool _soundChosen = false;
  bool _subtitleChosen = false;
  int _reserve = 0;
  bool _waiting = false;
  final Stopwatch _sinceJump = Stopwatch()..start();
  int _waits = 0;
  bool _switching = false;
  int _opening = 0;

  /// Where the open stream starts in the programme.
  Duration _base = Duration.zero;
  Duration? _target;

  LibraryChannel? current;

  /// The past programme being watched, or null when live.
  Programme? replay;

  /// The film or episode being watched; [current] is then null.
  Feature? feature;

  /// Called at the end of a [feature].
  VoidCallback? onFinished;

  /// Time since the start of the replay or video, to the second.
  final position = ValueNotifier(Duration.zero);
  PlaybackStatus status = PlaybackStatus.idle;

  /// HTTP answer to the last refused opening, when the server gave one.
  int? refusal;

  /// What the last failed try got: kept while the next one runs, so that the
  /// message does not blink. [answered] is null when nobody knows.
  ({int? code, bool? answered}) failure = (code: null, answered: null);
  bool _relayed = false;
  PictureFormat format = PictureFormat.fit;
  double volume = 80;
  bool muted = false;
  bool paused = false;

  /// The picture waits for the network.
  bool buffering = false;

  /// Live, but late since a pause.
  bool delayed = false;

  /// 1 is the normal speed. Live always plays at 1.
  double speed = 1;

  /// Positive when the sound comes later, in milliseconds.
  int soundDelay = 0;
  DateTime? sleepAt;

  double get _level => muted ? 0 : volume;
  bool get canSeek => replay != null || feature != null;

  /// Length of what can be sought, zero before it is known.
  Duration get length =>
      feature != null ? _player.state.duration : replay?.length ?? Duration.zero;

  List<AudioTrack> get audioTracks =>
      [for (final t in _player.state.tracks.audio) if (_isReal(t.id)) t];
  List<SubtitleTrack> get subtitles =>
      [for (final t in _player.state.tracks.subtitle) if (_isReal(t.id)) t];

  /// The first track plays when nothing says otherwise.
  AudioTrack? get audioTrack =>
      audioTracks
          .where((t) => t.id == (_soundTrack ?? _player.state.track.audio.id))
          .firstOrNull ??
      audioTracks.firstOrNull;
  SubtitleTrack? get subtitle => subtitles
      .where((t) => t.id == (_subtitleTrack ?? _player.state.track.subtitle.id))
      .firstOrNull;

  static bool _isReal(String id) => id != 'auto' && id != 'no';

  /// "1280 × 720, 25 i/s, h264, aac", or empty before the picture.
  String get streamSummary {
    final PlayerState(:width, :height, :track, :tracks) = _player.state;
    if (width == null || height == null) return '';
    final picture = tracks.video.where((t) => _isReal(t.id)).firstOrNull;
    final fps = track.video.fps ?? picture?.fps;
    return [
      '$width × $height',
      if (fps != null) '${fps.round()} i/s',
      ?(track.video.codec ?? picture?.codec),
      ?audioTrack?.codec,
    ].join(', ');
  }

  /// "FHD", "25 i/s", "Stéréo": what the picture and the sound are worth.
  List<String> get qualities {
    final PlayerState(:width, :height, :track, :tracks) = _player.state;
    if (width == null || height == null) return const [];
    final picture = tracks.video.where((t) => _isReal(t.id)).firstOrNull;
    final fps = track.video.fps ?? picture?.fps;
    return [
      switch (height) {
        > 1440 => '4K',
        > 1080 => 'QHD',
        > 720 => 'FHD',
        > 576 => 'HD',
        _ => 'SD',
      },
      if (fps != null) '${fps.round()} i/s',
      ?switch (audioTrack?.channelscount) {
        null || 0 => null,
        1 => 'Mono',
        2 => 'Stéréo',
        6 => '5.1',
        8 => '7.1',
        final count => '$count canaux',
      },
    ];
  }

  void chooseSpeed(double value) {
    speed = value;
    notifyListeners();
    unawaited(_player.setRate(value));
  }

  void chooseAudio(AudioTrack track) {
    _soundChosen = true;
    unawaited(_player.setAudioTrack(track));
  }

  void chooseSubtitle(SubtitleTrack? track) {
    _subtitleChosen = true;
    // The player says nothing when they go away.
    _subtitleTrack = track?.id;
    unawaited(_player.setSubtitleTrack(track ?? SubtitleTrack.no()));
  }

  /// Codes of the languages to look for, empty for none. Subtitles in the
  /// language of the sound would only repeat it: they stay away.
  Future<void> prefer({
    required String sound,
    required String subtitles,
  }) async {
    _prefersSound = sound.isNotEmpty;
    _prefersSubtitles = subtitles.isNotEmpty;
    // What is open keeps its tracks; the next one follows the new choice.
    _tracksOf = null;
    final any = _prefersSubtitles ? 'no' : 'yes';
    await _property('alang', sound);
    await _property('slang', subtitles);
    await _property('subs-fallback', any);
    await _property('subs-with-matching-audio', any);
  }

  /// A track chosen by hand stays for the channel or the whole series; the
  /// next one goes back to the preferred languages.
  Future<void> _forgetTracks(String? opened) async {
    if (opened != _tracksOf) {
      _tracksOf = opened;
      _soundChosen = _subtitleChosen = false;
    }
    if (_prefersSound && !_soundChosen) await _property('aid', 'auto');
    if (_prefersSubtitles && !_subtitleChosen) await _property('sid', 'auto');
  }

  /// The player takes the first subtitles of the language, often the forced
  /// ones: the whole ones instead, when there are some.
  void _preferWhole() {
    if (!_prefersSubtitles || _subtitleChosen) return;
    final shown = subtitle;
    if (shown == null || !isForcedName(shown.title)) return;
    final whole = subtitles
        .where((t) => t.language == shown.language && !isForcedName(t.title))
        .firstOrNull;
    if (whole == null) return;
    _subtitleTrack = whole.id;
    unawaited(_player.setSubtitleTrack(whole));
  }

  void chooseFormat(PictureFormat value) {
    format = value;
    notifyListeners();
  }

  void delaySound(int milliseconds) {
    soundDelay = milliseconds.clamp(-5000, 5000);
    notifyListeners();
    unawaited(_property('audio-delay', '${soundDelay / 1000}'));
  }

  /// Seconds kept in advance before the picture, and use of the video chip.
  Future<void> configure({required int buffer, required bool hardware}) async {
    // media_kit asks for a cache on disk, never written on Windows: memory only,
    // on every system.
    _reserve = buffer;
    await _property('cache-on-disk', 'no');
    await _property('demuxer-max-back-bytes', '${16 * 1024 * 1024}');
    await _property('prefetch-playlist', 'yes');
    await _property('hwdec', hardware ? 'auto-safe' : 'no');
  }

  Future<void> _property(String name, String value) async {
    if (_player.platform case final NativePlayer native) {
      await native.setProperty(name, value);
    }
  }

  Future<void> _refill(int seconds) =>
      _property('cache-pause-wait', '$seconds');

  void _starved() {
    unawaited(_refill(max(_reserve, _refills[min(_waits, _refills.length - 1)])));
    _waits++;
  }

  bool get _hasNext {
    final Playlist(:index, :medias) = _player.state.playlist;
    return _queued != null && index < medias.length - 1;
  }

  void _queueAgain() {
    final media = _queued;
    // A server that hangs up at once must not be called without end.
    if (media == null || _sinceQueued.elapsed < _shortest) return;
    _sinceQueued.reset();
    unawaited(_player.add(media));
  }

  static bool _isPlainStream(Uri url) =>
      url.path.endsWith('.ts') || url.path.endsWith('/timeshift.php');

  /// Stops by itself after [minutes]; zero cancels.
  void sleepAfter(int minutes) {
    _sleepTimer?.cancel();
    sleepAt = null;
    if (minutes > 0) {
      final length = Duration(minutes: minutes);
      sleepAt = DateTime.now().add(length);
      _sleepTimer = Timer(length, stop);
    }
    notifyListeners();
  }

  Future<void> open(
    LibraryChannel item, {
    Programme? replay,
    Duration from = Duration.zero,
  }) {
    _retried = false;
    _startCounting();
    _furthest = from;
    if (item.key != current?.key && soundDelay != 0) delaySound(0);
    return _open(item, replay, from);
  }

  Future<void> play(Feature video, {Duration from = Duration.zero}) {
    _retried = false;
    _tries = 0;
    if (soundDelay != 0) delaySound(0);
    return _playFrom(video, from);
  }

  Future<void> _playFrom(Feature video, Duration from) => _begin(
        Media('${video.url}', start: from),
        video: video,
        at: from,
      );

  /// Asked by the person: starts counting again.
  Future<void> retry() {
    _startCounting();
    return _callAgain();
  }

  /// The main button: when nothing came, it tries again.
  Future<void> pauseOrRetry() =>
      status == PlaybackStatus.failed ? retry() : togglePause();

  void _startCounting() {
    _tries = 0;
    _wrong = 0;
    _asking
      ..reset()
      ..start();
  }

  Future<void> _callAgain() async {
    if (feature case final video?) return _playFrom(video, position.value);
    if (current case final item?) await _open(item, replay, position.value);
  }

  Future<void> backToLive() async {
    if (current case final item?) await open(item);
  }

  Future<void> _open(
    LibraryChannel item,
    Programme? programme, [
    Duration from = Duration.zero,
  ]) {
    final channel = item.channel;
    // Servers count replays in whole minutes.
    final base =
        programme == null ? Duration.zero : Duration(minutes: from.inMinutes);
    final url = programme == null
        ? channel.streamUrl
        : _pastAddress(item, programme.after(base));
    return _begin(
      url == null ? null : Media('$url', httpHeaders: channel.headers),
      item: item,
      programme: programme,
      base: base,
      at: base,
      following: programme == null
          ? null
          : (received, {required stuck}) => _rest(
                item,
                programme,
                base,
                received,
                stuck ? Duration.zero : _margin,
              ),
    );
  }

  /// What follows a past programme cut [received] after [base], or null once
  /// it is over.
  Rest? _rest(
    LibraryChannel item,
    Programme programme,
    Duration base,
    Duration received,
    Duration margin,
  ) {
    final at = base + received;
    if (at > _endOf(programme) - _nearEnd) return null;
    final minute = Duration(minutes: (at - margin).inMinutes);
    final from = minute < base ? base : minute;
    final urls = catchupUrls(
      item.channel,
      programme.after(from),
      DateTime.now().toUtc(),
    );
    final url = urls.elementAtOrNull(_address);
    return url == null ? null : (url: url, overlap: at - from);
  }

  /// The end of the programme, or of what was shown of it so far.
  static Duration _endOf(Programme programme) {
    final aired = DateTime.now().toUtc().difference(programme.start);
    return aired < programme.length ? aired : programme.length;
  }

  Uri? _pastAddress(LibraryChannel item, Programme programme) {
    final urls = catchupUrls(item.channel, programme, DateTime.now().toUtc());
    if (urls.isEmpty) return null;
    _address = ((_known[item.sourceId] ?? 0) + _wrong) % urls.length;
    debugPrint('Replay : adresse ${_address + 1}, essai ${_tries + 1}');
    return urls[_address];
  }

  Future<void> _begin(
    Media? media, {
    LibraryChannel? item,
    Programme? programme,
    Feature? video,
    Duration base = Duration.zero,
    required Duration at,
    Following? following,
  }) async {
    final opening = ++_opening;
    _switching = true;
    _again?.cancel();
    _seekTimer?.cancel();
    _target = null;
    current = item;
    replay = programme;
    feature = video;
    _base = base;
    position.value = at;
    paused = false;
    delayed = false;
    refusal = null;
    _limit?.cancel();
    _relay.close();
    if (media == null) {
      failure = (code: null, answered: null);
      return _set(PlaybackStatus.failed);
    }
    // Once shown, the message stays until the picture is there.
    _set(_tries > _quiet ? PlaybackStatus.failed : PlaybackStatus.opening);
    final limit = programme == null ? _startLimit : _pastLimit;
    _limit = Timer(limit, _refused);
    if (programme == null && video == null && speed != 1) chooseSpeed(1);
    await _player.setVolume(_level);
    _waits = 0;
    await _refill(max(1, _reserve));
    await _property('cache-pause-initial', _reserve > 0 ? 'yes' : 'no');
    final live = item != null && programme == null;
    final url = Uri.parse(media.uri);
    final relayed =
        video == null ? _isPlainStream(url) : !url.path.endsWith('.m3u8');
    _relayed = relayed;
    _queued = live && !relayed ? media : null;
    final silence = switch (programme) {
      null when live => relayed ? _relaySilence : _silence,
      null => relayed ? _fileSilence : _silence,
      _ => relayed ? _fileSilence : _pastLimit.inSeconds,
    };
    await _property('network-timeout', '$silence');
    final file = programme != null && !url.path.endsWith('.m3u8');
    await _property('stream-lavf-o', file ? _oneConnection : '');
    if (opening != _opening) return;
    final played = relayed
        ? Media(
            '${await _relay.open(
              url,
              media.httpHeaders ?? const {},
              following: following,
              isFile: video != null,
            )}',
            start: media.start,
          )
        : media;
    if (opening != _opening) return;
    await _forgetTracks(video?.title.key ?? item?.key);
    if (opening != _opening) return;
    _soundTrack = null;
    _subtitleTrack = null;
    await _player.open(played);
    if (opening != _opening) return;
    if (_queued != null) {
      _sinceQueued
        ..reset()
        ..start();
      await _player.add(media);
      if (opening != _opening) return;
    }
    _switching = false;
  }

  void seekBy(Duration step) => seekTo((_target ?? position.value) + step);

  /// Moves in the replay. Going past the present leads back to live.
  void seekTo(Duration target) {
    if (feature != null) return _seekVideo(target);
    final programme = replay;
    if (programme == null) return;
    final elapsed = DateTime.now().toUtc().difference(programme.start);
    final end = elapsed < programme.length ? elapsed : programme.length;
    _target = position.value = target < Duration.zero
        ? Duration.zero
        : target > end
            ? end
            : target;
    _seekTimer?.cancel();
    _seekTimer = Timer(_seekPause, () {
      final (item, asked) = (current, _target);
      if (item == null || asked == null) return;
      unawaited(open(item, replay: asked >= end ? null : replay, from: asked));
    });
  }

  void _seekVideo(Duration wanted) {
    if (length == Duration.zero) return;
    final end = length - const Duration(seconds: 5);
    final target = wanted > end ? end : wanted;
    _target = position.value = target.isNegative ? Duration.zero : target;
    _seekTimer?.cancel();
    _seekTimer = Timer(_seekPause, () async {
      _sinceJump.reset();
      if (_target case final asked?) await _player.seek(asked);
      _target = null;
    });
  }

  Future<void> togglePause() async {
    if (status != PlaybackStatus.playing) return;
    paused = !paused;
    if (!canSeek) delayed = true;
    notifyListeners();
    await _player.playOrPause();
  }

  Future<void> setVolume(double value) async {
    volume = value.clamp(0, 100);
    muted = false;
    notifyListeners();
    await _player.setVolume(_level);
  }

  Future<void> toggleMute() async {
    muted = !muted;
    notifyListeners();
    await _player.setVolume(_level);
  }

  Future<void> stop() {
    sleepAfter(0);
    return leave();
  }

  /// Stops the picture and keeps the sleep timer.
  Future<void> leave() async {
    _limit?.cancel();
    _again?.cancel();
    _seekTimer?.cancel();
    _target = null;
    current = null;
    replay = null;
    feature = null;
    _relay.close();
    _set(PlaybackStatus.idle);
    await _player.stop();
  }

  void _started() {
    if (status != PlaybackStatus.opening && status != PlaybackStatus.failed) {
      return;
    }
    _limit?.cancel();
    _again?.cancel();
    // A replay may be cut at once: it counts again after a few seconds.
    if (replay == null) {
      _tries = 0;
    } else {
      debugPrint('Replay : image après ${_asking.elapsed.inSeconds} s');
    }
    _sinceJump.reset();
    // The stream that takes over starts at once.
    unawaited(_property('cache-pause-initial', 'no'));
    _set(PlaybackStatus.playing);
  }

  bool get _willCallAgain => _again?.isActive ?? false;
  int get _quiet => replay == null ? _quietTries : _pastTries;

  void _replayMoves() {
    if (position.value < _furthest + _firstSeconds) return;
    _tries = 0;
    _asking.reset();
    if (current case final item?) _known[item.sourceId] = _address;
  }

  void _refused() {
    if (status == PlaybackStatus.idle || _willCallAgain) return;
    _limit?.cancel();
    failure = (code: refusal, answered: _relayed ? _relay.answered : null);
    final live = current != null && replay == null;
    if (replay != null) {
      debugPrint('Replay : refus ${refusal ?? 'sans réponse'} '
          'après ${_asking.elapsed.inSeconds} s');
      if (_isUnknown(refusal)) _wrong++;
    }
    final more = _tries < (live ? _mostTries : _quiet) &&
        (replay == null || _asking.elapsed < _patience);
    if (more) {
      final pause = _pauses[min(_tries, _pauses.length - 1)];
      _again = Timer(Duration(seconds: pause), _callAgain);
      _tries++;
    }
    if (!more || _tries > _quiet) {
      _set(PlaybackStatus.failed);
    } else if (status == PlaybackStatus.playing) {
      _set(PlaybackStatus.opening);
    }
  }

  /// "Not found" and the like. A busy or broken server knows the address.
  static bool _isUnknown(int? answer) =>
      answer != null &&
      answer >= 400 &&
      answer < 500 &&
      !const {401, 403, 429}.contains(answer);

  /// The end of a replay leads back to live. A live stream has no end: reopen
  /// it once, then let the person decide.
  void _interrupted() {
    if (feature case final video?) return _videoEnded(video);
    final item = current;
    if (item == null || status == PlaybackStatus.failed || _willCallAgain) {
      return;
    }
    if (replay case final programme?) return _replayEnded(item, programme);
    if (status == PlaybackStatus.playing) _retried = false;
    if (_retried) return _refused();
    _retried = true;
    unawaited(_open(item, replay, position.value));
  }

  /// Cut before its end, a replay goes on from the same place.
  void _replayEnded(LibraryChannel item, Programme programme) {
    final end = _endOf(programme);
    final at = position.value;
    if (status == PlaybackStatus.playing && at > end - _nearEnd) {
      unawaited(open(item));
      return;
    }
    debugPrint('Replay : coupé à ${at.inSeconds} s sur ${end.inSeconds}');
    if (at > _furthest) _furthest = at;
    // What is left of the cut stream must not count as a start.
    _switching = true;
    _refused();
  }

  void _videoEnded(Feature video) {
    if (status == PlaybackStatus.failed || _willCallAgain) return;
    final rest = length - position.value;
    if (length > Duration.zero && rest < const Duration(seconds: 30)) {
      onFinished?.call();
    } else if (_retried) {
      _refused();
    } else {
      _retried = true;
      unawaited(_playFrom(video, position.value));
    }
  }

  void _set(PlaybackStatus value) {
    status = value;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final timer in [_limit, _again, _seekTimer, _sleepTimer]) {
      timer?.cancel();
    }
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    position.dispose();
    unawaited(_relay.dispose());
    _player.dispose();
    super.dispose();
  }
}
