import 'dart:async';

import '../core/agenda.dart';
import '../core/catalogue.dart';
import '../core/languages.dart';
import '../core/library.dart';
import '../core/models/programme.dart';
import '../core/profiles.dart';
import '../core/settings.dart';
import '../core/sources/catchup_url.dart';
import '../core/storage/settings_store.dart';
import '../core/sync/account_client.dart';
import '../core/sync/account_sync.dart';
import '../core/sync/group_lists.dart';
import '../core/sync/presence.dart';
import '../core/sync/shared_entries.dart';
import 'one_place.dart';
import 'playback.dart';
import 'watch_time.dart';

/// What happens around the picture: history, positions, reminders.
class Viewing {
  Viewing({
    required this.library,
    required this.playback,
    required this.store,
    required this.profiles,
    required Uri accountServer,
    required String deviceName,
    required this.onReminder,
    required this.onVideoStarted,
    required this.onVideoFinished,
  }) : catalogue = Catalogue(library, store) {
    agenda = Agenda(store, onDue: _due, lead: _lead);
    _groups = GroupLists(library, catalogue);
    account = AccountSync(
      client: AccountClient(accountServer),
      store: store,
      entries: SharedEntries(
        library,
        catalogue,
        agenda,
        _groups,
        profiles,
        store.profile,
      ),
      device: deviceName,
    );
    _presence = Presence(
      () => account.opened,
      isLimited: (id) =>
          library.sources.any((s) => s.id == id && s.isSubscription),
    );
    place = OnePlace(
      library: library,
      catalogue: catalogue,
      playback: playback,
      presence: _presence,
      channel: _watch,
      video: _watchVideo,
    );
    catalogue.asksFacts = _askFacts;
    library.onSaved = account.touch;
    profiles.onSaved = account.touch;
    catalogue.watching
      ..onSaved = account.touch
      ..onMoved = account.touchLater;
    library.addListener(_configure);
    playback
      ..position.addListener(_keepPosition)
      ..onFinished = _finished;
  }

  static const _videoStep = Duration(seconds: 30);

  final Library library;
  final Playback playback;
  final SettingsStore store;
  final Profiles profiles;
  final Catalogue catalogue;
  late final Agenda agenda;
  late final AccountSync account;
  late final Presence _presence;
  late final GroupLists _groups;
  late final OnePlace place;
  final void Function(Plan plan) onReminder;
  final void Function() onVideoStarted;

  /// After a film, or the last episode of a series.
  final void Function() onVideoFinished;
  late final _watchTime = WatchTime(
    library,
    () => playback.status == PlaybackStatus.playing && !playback.paused
        ? playback.current
        : null,
  );
  (int, bool)? _configured;
  (int, int)? _languages;

  Settings get _settings => library.settings;

  /// How far an arrow goes in what is playing.
  Duration get step =>
      playback.feature == null ? _settings.replayStep : _videoStep;

  Future<void> start() async {
    await library.start();
    await playback.setVolume(library.volume);
    await agenda.start();
    // Only once everything is read: what is missing would count as removed.
    await catalogue.watching.start();
    await account.load();
    _received = account.start();
    unawaited(_received);
  }

  Future<TitleFacts?> _askFacts(TitleKind kind, int id) async {
    final open = account.opened;
    if (open == null) return null;
    try {
      return await open.client.title(open.token, kind, id);
    } on Object {
      // No network, or an older service: the title keeps what its source says.
      return null;
    }
  }

  Future<void> _received = Future.value();

  /// Ends with the first exchange with the account, done or failed.
  Future<void> get received => _received.catchError((Object _) {});

  /// Ends once the changes made elsewhere are here, or after a short while.
  Future<void> get upToDate => _received
      .timeout(const Duration(seconds: 2), onTimeout: () {})
      .catchError((Object _) {});

  void _configure() {
    final languages = (
      _settings[Setting.soundLanguage],
      _settings[Setting.subtitleLanguage],
    );
    if (languages != _languages) {
      _languages = languages;
      unawaited(playback.prefer(
        sound: languageCodes(languages.$1),
        subtitles: languageCodes(languages.$2),
      ));
    }
    final wanted = (
      _settings[Setting.bufferSeconds],
      _settings.on(Setting.hardware),
    );
    if (wanted == _configured) return;
    _configured = wanted;
    unawaited(playback.configure(buffer: wanted.$1, hardware: wanted.$2));
  }

  void watch(
    LibraryChannel item, [
    Programme? replay,
    Duration from = Duration.zero,
  ]) {
    forgetAside();
    place.claim(
      item.sourceId,
      key: item.key,
      name: item.name,
      play: (_) => _watch(item, replay, from),
    );
  }

  /// Shows [item] to someone choosing a channel: it does not count as watched
  /// yet, and nothing is asked when another device plays.
  void preview(LibraryChannel item) {
    forgetAside();
    place.claim(
      item.sourceId,
      key: item.key,
      name: item.name,
      quiet: true,
      play: (_) {
        _previewed = item;
        unawaited(playback.open(item));
      },
    );
  }

  LibraryChannel? _previewed;

  /// The person leaves the choice for the picture: they watch it from now on.
  void keepPreview() {
    final item = _previewed;
    _previewed = null;
    if (item == null || item.key != playback.current?.key) return;
    library.watch(item);
    _watchTime.opened(item);
  }

  void _watch(LibraryChannel item, Programme? replay, Duration from) {
    _previewed = null;
    library.watch(item);
    _watchTime.opened(item);
    unawaited(playback.open(item, replay: replay, from: from));
  }

  void watchVideo(Feature video, Duration from) {
    forgetAside();
    place.claim(
      video.title.sourceId,
      key: video.key,
      name: video.fullName,
      play: (at) => _watchVideo(video, at ?? from),
    );
  }

  void _watchVideo(Feature video, Duration from) {
    unawaited(playback.play(video, from: from));
    onVideoStarted();
  }

  /// The live programme, when the server allows to go back in it.
  Programme? get _rewindable {
    final item = playback.current;
    if (item == null || playback.replay != null) return null;
    final now = DateTime.now().toUtc();
    final programme = library.guide.onAir(item, now);
    return programme != null && canReplay(item.channel, programme, now)
        ? programme
        : null;
  }

  /// True in a video, a replay, or live when it can be rewound.
  bool get canSeek => playback.canSeek || _rewindable != null;

  void seekBy(Duration step) {
    if (playback.canSeek) return playback.seekBy(step);
    if (_rewindable case final programme? when step.isNegative) {
      _rewind(
        programme,
        DateTime.now().toUtc().difference(programme.start) + step,
      );
    }
  }

  void seekTo(Duration at) {
    if (playback.canSeek) return playback.seekTo(at);
    if (_rewindable case final programme?) {
      final elapsed = DateTime.now().toUtc().difference(programme.start);
      if (at < elapsed) _rewind(programme, at);
    }
  }

  void _rewind(Programme programme, Duration at) => unawaited(playback.open(
        playback.current!,
        replay: programme,
        from: at.isNegative ? Duration.zero : at,
      ));

  /// The episode or the past programme [step] further, ready to play.
  void Function()? beside(int step) {
    if (playback.feature case final video?) {
      final other = catalogue.beside(video, step);
      return other == null ? null : () => watchVideo(other, Duration.zero);
    }
    final item = playback.current;
    if (item == null) return null;
    final now = DateTime.now().toUtc();
    final shown = playback.replay ?? library.guide.onAir(item, now);
    if (shown == null) return null;
    final programmes = library.guide.of(item);
    final index = programmes
        .indexWhere((p) => p.start.isAtSameMomentAs(shown.start));
    final other = index < 0 || index + step < 0
        ? null
        : programmes.elementAtOrNull(index + step);
    if (other == null || !other.start.isBefore(now)) return null;
    if (other.isOnAirAt(now)) return playback.backToLive;
    return canReplay(item.channel, other, now)
        ? () => watch(item, other)
        : null;
  }

  void _finished() {
    final next = beside(1);
    next == null ? onVideoFinished() : next();
  }

  /// Stops the video and gives its title, to go back to its page.
  VideoTitle? leaveVideo() {
    final title = playback.feature?.title;
    if (title == null) return null;
    catalogue.watching.save();
    unawaited(playback.leave());
    return title;
  }

  /// What nobody sees for now, to go on with once the picture is back.
  ({LibraryChannel item, Programme? replay, Duration at})? _left;

  /// A page without the picture is open.
  bool _covered = false;

  /// Another application is in front.
  bool _away = false;

  /// The channel that comes back with the picture.
  LibraryChannel? get aside => _left?.item;

  void forgetAside() => _left = null;

  /// A page without the picture opens: nothing goes on behind it.
  void cover() {
    if (_covered) return;
    _covered = true;
    _setAside();
  }

  bool get covered => _covered;

  /// The picture has its place again.
  void uncover() {
    if (!_covered) return;
    _covered = false;
    _bringBack();
  }

  /// Plays [item], once its picture can be seen.
  void resume(LibraryChannel item) {
    _left = (item: item, replay: null, at: Duration.zero);
    _bringBack();
  }

  /// Another application comes to the front, and the system may close this one
  /// at any time. A live channel would go on downloading for nobody.
  void leaveScreen() {
    account.rest();
    unawaited(keepAll());
    _away = true;
    _setAside();
  }

  void _setAside() {
    // A film waits, on its picture.
    if (playback.feature != null) {
      if (!playback.paused) unawaited(playback.togglePause());
      return;
    }
    final item = playback.current;
    if (item == null) return;
    _left = (
      item: item,
      replay: playback.replay,
      at: playback.position.value,
    );
    unawaited(playback.leave());
  }

  /// In front again, after a sleep too: what was missed is asked at once.
  void wake() {
    unawaited(account.sync());
    unawaited(library.askMissing());
  }

  void comeBack() {
    account.listen();
    _away = false;
    _bringBack();
  }

  void _bringBack() {
    final left = _left;
    if (left == null || _covered || _away) return;
    watch(left.item, left.replay, left.replay == null ? Duration.zero : left.at);
  }

  /// Before leaving: everything must be on the disk.
  Future<void> keepAll() async {
    if (playback.feature != null) catalogue.watching.save();
    await account.finish();
    await store.settled.timeout(
      const Duration(seconds: 2),
      onTimeout: () {},
    );
  }

  /// Before another profile opens on the same files.
  Future<void> close() async {
    if (playback.feature != null) catalogue.watching.save();
    await playback.leave();
    await leaveAccount();
    await account.leave();
    await library.settled;
  }

  /// Starts with the groups hidden in the first profile.
  Future<Profile> addProfile(String name) async {
    final profile = profiles.add(name);
    final hidden = store.profile == Profile.mainId
        ? {...library.hiddenGroups}
        : (await store.of(Profile.mainId).loadPreferences()).hiddenGroups;
    HiddenGroups(hidden).split(library.sources.map((s) => s.id));
    account.give(profile.id, SharedEntries.hiddenGroup, hidden);
    return profile;
  }

  void removeProfile(Profile profile) {
    account.forget(profile.id);
    profiles.remove(profile);
    profiles.clean();
  }

  /// The other devices must not take this one for a player any more.
  Future<void> leaveAccount() =>
      _presence.stopped().timeout(const Duration(seconds: 1), onTimeout: () {});

  void _keepPosition() {
    if (playback.feature case final video?) {
      catalogue.watching.keep(
        video,
        playback.position.value,
        playback.length,
      );
    }
  }

  Duration _lead() => Duration(minutes: _settings[Setting.remindBefore]);

  void _due(Plan plan) {
    if (library.byKey(plan.channelKey) != null) onReminder(plan);
  }

  void dispose() {
    _watchTime.dispose();
    library.removeListener(_configure);
    playback
      ..position.removeListener(_keepPosition)
      ..onFinished = null;
    place.dispose();
    _groups.dispose();
    library.onSaved = null;
    profiles.onSaved = null;
    account.dispose();
    agenda.dispose();
    catalogue.dispose();
  }
}
