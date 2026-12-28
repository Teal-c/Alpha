import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'around.dart';
import 'guide/guide.dart';
import 'guide/guide_file.dart';
import 'guide/guide_loader.dart';
import 'guide/missing_programmes.dart';
import 'hidden_groups.dart';
import 'models/channel.dart';
import 'models/library_channel.dart';
import 'models/programme.dart';
import 'models/source.dart';
import 'network/resolver.dart';
import 'settings.dart';
import 'recents.dart';
import 'shelf.dart';
import 'sources/patience.dart';
import 'sources/source_exception.dart';
import 'sources/source_loader.dart';
import 'storage/library_cache.dart';
import 'storage/secret_box.dart';
import 'storage/settings_store.dart';

export 'hidden_groups.dart';
export 'models/library_channel.dart';

enum GuideStatus { none, loading, ready, failed }

typedef SourceLoader = Future<LoadedSource> Function(Source source);
typedef GuideLoader = Future<List<Programme>> Function(
  Uri url,
  Map<String, int> archive,
  File file,
);

/// Sources, channels, favourites and guide of the application.
class Library extends ChangeNotifier {
  Library(
    this._store, {
    this._loadSource = loadSource,
    this._loadGuide = loadGuide,
    this._loadProgrammes = loadProgrammes,
    this._picked = false,
    this._guarded = false,
  }) : _cache = LibraryCache(_store.folder, _store.box);

  /// How old the date of the channel being watched may become.
  static const _fresh = Duration(minutes: 10);

  final SettingsStore _store;

  bool _picked;
  bool _guarded;

  /// Only the ticked groups exist in this profile, everywhere.
  bool get picked => _picked;

  /// Leaving this profile takes a code: nothing here may show more than what
  /// was chosen for it.
  bool get guarded => _guarded;
  final LibraryCache _cache;
  final SourceLoader _loadSource;
  final GuideLoader _loadGuide;
  final ProgrammesLoader _loadProgrammes;
  late final MissingProgrammes _missingProgrammes = MissingProgrammes(
    _loadProgrammes,
    sourceOf: (id) => sources.where((s) => s.id == id).firstOrNull,
    onFound: (_) {
      _missingProgrammes.fill(guide, _offsetOf);
      notifyListeners();
    },
  );

  List<Source> sources = [];
  Map<String, SourceFailure> failures = {};
  final Map<String, LoadedSource> _loaded = {};

  /// Those of the sources, and those this profile may see.
  List<LibraryChannel> _all = [];
  List<LibraryChannel> _channels = [];
  Map<String, LibraryChannel> _byKey = {};

  /// The channels of the open [shelf].
  List<LibraryChannel> visible = [];
  Map<String, int> _places = const {};

  /// Every group, hidden ones included.
  List<SourceGroup> allGroups = [];
  final Map<SourceGroup, int> _groupSizes = {};
  Set<SourceGroup> _off = const {};
  Preferences _saved = Preferences();

  /// One list for each way of choosing, so that none is lost: see [hides].
  Set<String> hiddenGroups = {};
  Set<String> pickedGroups = {};
  Set<String> hiddenChannels = {};
  Set<String> _favourites = {};

  /// Chosen by the person. Empty: the order of the lists.
  List<String> _favouriteOrder = [];
  Map<String, String> _names = {};
  Map<String, int> _guideOffsets = {};
  Recents _recents = Recents(const [], const {}, DateTime(0));
  List<String> _lastChannels = [];
  Map<String, int> _playedAt = {};
  Guide guide = Guide();
  GuideStatus guideStatus = GuideStatus.none;
  DateTime? updatedAt;
  bool loading = true;

  /// Told at each change of a choice or of the sources.
  void Function()? onSaved;

  Shelf shelf = Shelf.all;
  ChannelOrder order = ChannelOrder.source;
  double volume = 80;
  String? _dns;
  String? _watched;
  String? _previous;
  int _guideRun = 0;
  bool _closed = false;
  Timer? _timer;
  final _patience = Patience();

  Settings get settings => _saved.settings;

  List<SourceGroup> get groups =>
      [for (final g in allGroups) if (!_off.contains(g)) g];

  /// With one source, its name says nothing.
  bool get hasSeveralSources => sources.length > 1;

  /// The name of a source, or null when it is alone or gone.
  String? nameAmongSources(String id) => hasSeveralSources
      ? sources.where((s) => s.id == id).firstOrNull?.name
      : null;

  List<Shelf> get shelves => [
        Shelf.favourites,
        Shelf.all,
        Shelf.history,
        for (final group in groups) Shelf.group(group),
      ];

  /// Every channel that the person did not hide.
  Iterable<LibraryChannel> get shown => _channels.where(
        (c) => !_off.contains(c.group) && !hiddenChannels.contains(c.key),
      );

  /// In the order of the lists, without the hidden channels.
  List<LibraryChannel> get favourites {
    final items = [
      for (final item in _channels)
        if (isFavourite(item) && !hiddenChannels.contains(item.key)) item,
    ];
    _sort(items);
    return items;
  }

  bool get hasArrangedFavourites => _favouriteOrder.isNotEmpty;

  /// As the list of favourites shows them.
  List<LibraryChannel> get arrangedFavourites => _arrange(favourites);

  /// Those that were never placed go last, as they came.
  List<LibraryChannel> _arrange(List<LibraryChannel> items) {
    final places = {for (final (i, key) in _favouriteOrder.indexed) key: i};
    return [
      ...items.where((c) => places.containsKey(c.key)).toList()
        ..sort((a, b) => places[a.key]! - places[b.key]!),
      ...items.where((c) => !places.containsKey(c.key)),
    ];
  }

  /// [keys] in the order wanted; none gives back the order of the lists.
  void arrangeFavourites(List<String> keys) {
    final placed = {...keys};
    _favouriteOrder = [
      ...keys,
      // Hidden, or from a source that is not read: they keep a place.
      if (keys.isNotEmpty)
        for (final key in _favouriteOrder)
          if (!placed.contains(key) && _favourites.contains(key)) key,
    ];
    _filter();
    _save();
  }

  /// The last one watched first, then the others in the order of the lists.
  List<LibraryChannel> get favouritesByUse {
    final items = favourites;
    final places = {for (final (i, item) in items.indexed) item.key: i};
    int date(LibraryChannel item) =>
        _playedAt[item.key] ?? _recents.dates[item.key] ?? 0;
    return items
      ..sort((a, b) {
        final order = date(b).compareTo(date(a));
        return order != 0 ? order : places[a.key]! - places[b.key]!;
      });
  }

  /// The channels watched, the latest first.
  Iterable<LibraryChannel> get recents =>
      _recents
          .within(settings[Setting.recentHours], DateTime.now())
          .map((key) => _byKey[key])
          .nonNulls;

  bool isRecent(LibraryChannel item) => _recents
      .within(settings[Setting.recentHours], DateTime.now())
      .contains(item.key);

  /// To open again at the start, even when it was not watched for long. The
  /// last one of all the devices of the account.
  LibraryChannel? get lastChannel => _latest.firstOrNull;

  Iterable<LibraryChannel> get _latest => [
        ?_lastDated,
        ..._lastChannels,
        ..._recents.keys,
      ].map((key) => _byKey[key]).nonNulls;

  /// The dates go through the account, [_lastChannels] does not.
  String? get _lastDated {
    String? last;
    var latest = 0;
    for (final dates in [_playedAt, _recents.dates]) {
      for (final MapEntry(:key, value: date) in dates.entries) {
        if (date > latest && _byKey.containsKey(key)) {
          (last, latest) = (key, date);
        }
      }
    }
    return last;
  }

  /// The channel watched before the current one.
  LibraryChannel? get previousChannel =>
      _byKey[_previous] ?? _latest.where((c) => c.key != _watched).firstOrNull;

  /// As the source gave them, or null before they are read.
  List<Channel>? channelsOf(String sourceId) => _loaded[sourceId]?.channels;

  LibraryChannel? byKey(String key) => _byKey[key];

  bool get showsNumbers => settings[Setting.numbers] != Setting.noNumbers;

  bool get _hasSourceNumbers =>
      settings[Setting.numbers] == Setting.sourceNumbers;

  /// Its place in the open list, or in its own group when it is not there.
  /// Null when the numbers are hidden.
  int? numberOf(LibraryChannel item) {
    if (!showsNumbers) return null;
    if (_hasSourceNumbers) return item.channel.number;
    if (_places[item.key] case final place?) return place;
    final index =
        shown.where((c) => c.group == item.group).toList().indexOf(item);
    return index < 0 ? null : index + 1;
  }

  /// What the digits of the remote control ask for.
  LibraryChannel? byNumber(int number) => _hasSourceNumbers
      ? shown.where((c) => c.channel.number == number).firstOrNull
      : number > 0
          ? visible.elementAtOrNull(number - 1)
          : null;

  int sizeOf(Shelf shelf) => switch (shelf.kind) {
        ShelfKind.all => _groupSizes.entries
            .where((e) => !_off.contains(e.key))
            .fold(0, (sum, e) => sum + e.value),
        ShelfKind.favourites => _channels.where(isFavourite).length,
        ShelfKind.history => recents.length,
        ShelfKind.group => _groupSizes[shelf.group] ?? 0,
      };

  Future<void> start() async {
    _saved = await _store.loadPreferences();
    _favourites = {..._saved.favourites};
    _favouriteOrder = [..._saved.favouriteOrder];
    hiddenGroups = {..._saved.hiddenGroups};
    pickedGroups = {...?_saved.pickedGroups};
    if (picked && _saved.pickedGroups == null) {
      // Older files have the ticked groups there.
      pickedGroups = hiddenGroups;
      hiddenGroups = {};
    }
    hiddenChannels = {..._saved.hiddenChannels};
    _names = {..._saved.names};
    _guideOffsets = {..._saved.guideOffsets};
    _recents = Recents(_saved.history, _saved.recentDates, DateTime.now());
    _lastChannels = [..._saved.lastChannels];
    _playedAt = {..._saved.playedAt};
    order = _saved.order;
    volume = _saved.volume;
    _followDns(_saved.dns);
    try {
      sources = await _store.loadSources();
    } on SecretBoxException {
      // From another device: the account gives them back.
    } on FormatException {
      // Damaged: the same.
    }
    _timer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (settings[Setting.refreshHours] > 0 && _isStale) unawaited(refresh());
    });
    final saved = sources.isEmpty ? null : await _cache.load();
    for (final source in sources) {
      if (saved?.sources[source.id] case final known?) _loaded[source.id] = known;
    }
    if (_loaded.isEmpty) return refresh();
    updatedAt = saved!.time;
    loading = false;
    _index();
    unawaited(_openGuide(fromFiles: true).then((_) async {
      if (_isStale) await refresh();
    }));
    // Came from the account since: the others do not wait for it.
    unawaited(askMissing());
  }

  bool get _isStale {
    final time = updatedAt;
    return time == null ||
        DateTime.now().difference(time) >=
            Duration(hours: settings[Setting.refreshHours]);
  }

  /// Checks the source first: a wrong password is never saved.
  Future<void> addSource(Source source) async {
    final loaded = await _loadSource(source);
    // Its groups are all new: nothing chosen before is about them.
    HiddenGroups(hiddenGroups).split(sources.map((s) => s.id));
    _save();
    await _saveSources([...sources, source]);
    _loaded[source.id] = loaded;
    _changed();
  }

  /// Another name, address or password for a source, which keeps its id and
  /// so everything chosen or watched there. Checked like a new one.
  Future<void> updateSource(Source source) async {
    final old = sources.firstWhere((s) => s.id == source.id);
    final renamed = mapEquals(
      {...old.toJson(), 'name': source.name},
      source.toJson(),
    );
    final loaded = renamed ? null : await _loadSource(source);
    await _saveSources([
      for (final s in sources) s.id == source.id ? source : s,
    ]);
    if (loaded == null) return _index();
    _loaded[source.id] = loaded;
    failures.remove(source.id);
    _changed();
  }

  Future<void> removeSource(Source source) async {
    await _saveSources([for (final s in sources) if (s.id != source.id) s]);
    _loaded.remove(source.id);
    failures.remove(source.id);
    _changed();
  }

  /// Takes the sources and the choices of the account.
  Future<void> adopt(List<Source> next, Preferences choices) async {
    final before = {for (final s in sources) s.id: s.toJson()};
    final changed = next.length != sources.length ||
        next.any((s) => !mapEquals(before[s.id], s.toJson()));
    final shifted = !mapEquals(_guideOffsets, choices.guideOffsets);
    _favourites = choices.favourites;
    _favouriteOrder = choices.favouriteOrder;
    hiddenGroups = choices.hiddenGroups;
    pickedGroups = {...?choices.pickedGroups};
    hiddenChannels = choices.hiddenChannels;
    _names = choices.names;
    _guideOffsets = choices.guideOffsets;
    _recents = Recents(choices.history, choices.recentDates, DateTime.now());
    _playedAt = choices.playedAt;
    _followDns(choices.dns);
    _save();
    if (changed) {
      _loaded.removeWhere((id, _) => next.every((s) => s.id != id));
      await _saveSources(next);
    }
    _index();
    if (changed) {
      unawaited(refresh());
    } else if (shifted) {
      unawaited(_openGuide(fromFiles: true));
    }
  }

  /// [from] becomes [to], with everything chosen on its channels.
  Future<void> moveSource(Source from, Source to) async {
    String key(String old) => movedKey(old, from.id, to.id);
    _favourites = {..._favourites.map(key)};
    _favouriteOrder = [..._favouriteOrder.map(key)];
    hiddenChannels = {...hiddenChannels.map(key)};
    hiddenGroups = HiddenGroups(hiddenGroups).moved(from.id, to.id);
    pickedGroups = HiddenGroups(pickedGroups).moved(from.id, to.id);
    _names = {for (final e in _names.entries) key(e.key): e.value};
    _guideOffsets = {for (final e in _guideOffsets.entries) key(e.key): e.value};
    _recents = _recents.moved(key);
    _lastChannels = [..._lastChannels.map(key)];
    _playedAt = {for (final e in _playedAt.entries) key(e.key): e.value};
    if (_loaded.remove(from.id) case final loaded?) _loaded[to.id] = loaded;
    _save();
    await _saveSources([for (final s in sources) identical(s, from) ? to : s]);
    _cache.save(_loaded, updatedAt ?? DateTime.now());
    _index();
  }

  Future<void> _saveSources(List<Source> next) async {
    await _store.saveSources(next);
    sources = next;
    onSaved?.call();
  }

  /// Asks every source again. A source that fails keeps its last channels.
  Future<void> refresh() => _ask([...sources]);

  /// Without any channel yet. Only the person can put a wrong password right.
  List<Source> get _missing => [
        for (final source in sources)
          if (!_loaded.containsKey(source.id) &&
              (failures[source.id] ?? SourceFailure.unreachable) ==
                  SourceFailure.unreachable)
            source,
      ];

  /// Asks the sources that did not answer, now that they may.
  Future<void> askMissing() async {
    if (loading || _missing.isEmpty) return;
    _patience.reset();
    await _ask(_missing);
  }

  Future<void> _ask(List<Source> asked) async {
    final whole = asked.length == sources.length;
    loading = true;
    notifyListeners();
    final failed = <String, SourceFailure>{};
    final results = await Future.wait([
      for (final source in asked) _tryLoad(source, failed),
    ]);
    // Another profile has the files now.
    if (_closed) return;
    for (final (index, loaded) in results.indexed) {
      final source = asked[index];
      if (loaded != null && sources.contains(source)) {
        _loaded[source.id] = loaded;
      }
    }
    failures = {
      for (final source in sources)
        if (!asked.contains(source)) source.id: ?failures[source.id],
      ...failed,
    };
    _changed(fresh: results.any((loaded) => loaded != null), whole: whole);
    if (_missing.isEmpty) {
      _patience.reset();
    } else {
      _patience.again(() {
        if (!loading && _missing.isNotEmpty) unawaited(_ask(_missing));
      });
    }
  }

  Future<LoadedSource?> _tryLoad(
    Source source,
    Map<String, SourceFailure> failed,
  ) async {
    try {
      return await _loadSource(source);
    } on SourceException catch (error) {
      failed[source.id] = error.failure;
      return null;
    }
  }

  /// Without [whole], only a part was asked: the rest is as old as before.
  void _changed({bool fresh = true, bool whole = true}) {
    loading = false;
    if (fresh) {
      final now = DateTime.now();
      updatedAt = whole ? now : updatedAt ?? now;
      _cache.save(_loaded, updatedAt!);
    }
    _index();
    // The guides already on the disk are not downloaded again for one more.
    unawaited(_openGuide(fromFiles: !whole));
  }

  @override
  void notifyListeners() {
    if (!_closed) super.notifyListeners();
  }

  void _index() {
    _all = [
      for (final source in sources)
        for (final channel in _loaded[source.id]?.channels ?? const [])
          LibraryChannel(
            source.id,
            channel,
            _names['${source.id}/${channel.id}'],
          ),
    ];
    _groupSizes.clear();
    for (final item in _all) {
      _groupSizes.update(item.group, (n) => n + 1, ifAbsent: () => 1);
    }
    allGroups = [for (final g in _groupSizes.keys) if (g.name.isNotEmpty) g];
    _findHidden();
    _channels = picked
        ? [
            for (final item in _all)
              if (!hides(HiddenGroups.live, item.group)) item,
          ]
        : _all;
    _byKey = {for (final item in _channels) item.key: item};
    if (shelf.kind == ShelfKind.group && !groups.contains(shelf.group)) {
      shelf = Shelf.all;
    }
    _filter();
  }

  /// Reads the saved guides, or downloads them again.
  Future<void> _openGuide({bool fromFiles = false}) async {
    final run = ++_guideRun;
    final archive = <String, int>{};
    // The file on the disk serves every profile.
    for (final item in _all) {
      final id = item.channel.guideId?.toLowerCase();
      if (id == null) continue;
      archive[id] = max(archive[id] ?? 0, item.channel.catchup?.days ?? 0);
    }
    final wanted = [
      for (final source in sources)
        for (final (i, url) in (_loaded[source.id]?.guideUrls ?? []).indexed)
          (source.id, url, _cache.guide(source.id, i)),
    ];
    if (wanted.isEmpty || archive.isEmpty) {
      guide = Guide();
      guideStatus = GuideStatus.none;
      return notifyListeners();
    }
    guideStatus = GuideStatus.loading;
    notifyListeners();
    final next = Guide();
    var failed = false;
    for (final (sourceId, url, file) in wanted) {
      List<Programme>? programmes;
      if (fromFiles) programmes = await readGuide(file);
      try {
        programmes ??= await _loadGuide(url, archive, file);
      } on SourceException {
        failed = true;
        programmes = await readGuide(file);
      }
      // A newer request started meanwhile: its result wins.
      if (run != _guideRun) return;
      next.add(
        sourceId,
        programmes ?? const [],
        Duration(minutes: guideOffset(sourceId)),
      );
    }
    _missingProgrammes.fill(next, _offsetOf);
    guide = next;
    guideStatus =
        failed && next.isEmpty ? GuideStatus.failed : GuideStatus.ready;
    notifyListeners();
  }

  int guideOffset(String sourceId) => _guideOffsets[sourceId] ?? 0;

  Duration _offsetOf(String sourceId) =>
      Duration(minutes: guideOffset(sourceId));

  /// The programmes of a channel on the screen: when the guide has none, its
  /// source is asked for this one.
  List<Programme> programmesOf(LibraryChannel? item) {
    if (item != null &&
        guideStatus != GuideStatus.loading &&
        guide.lacks(item, DateTime.now().toUtc())) {
      _missingProgrammes.want(item);
    }
    return guide.of(item);
  }

  List<Programme> programmesBetween(
    LibraryChannel item,
    DateTime from,
    DateTime to,
  ) =>
      [
        for (final p in programmesOf(item))
          if (p.stop.isAfter(from) && p.start.isBefore(to)) p,
      ];

  /// The same, for what is on now.
  Programme? onAir(LibraryChannel? item, DateTime time) =>
      programmesOf(item).where((p) => p.isOnAirAt(time)).firstOrNull;

  /// For the guides that are some hours early or late.
  void setGuideOffset(String sourceId, int minutes) {
    _guideOffsets[sourceId] = minutes;
    _save();
    unawaited(_openGuide(fromFiles: true));
  }

  void choose(Setting setting, int value) {
    settings[setting] = value;
    _save();
    _filter();
  }

  /// As [Preferences.dns]. Counts from the next connection.
  void chooseDns(String choice) {
    _followDns(choice);
    _save();
  }

  void _followDns(String? choice) {
    _dns = choice;
    resolver.follow(choice);
  }

  /// The shelf [step] further than the open one: see [around].
  void showBeside(int step, {bool held = false}) {
    final all = shelves;
    show(all[around(all.indexOf(shelf), step, all.length, held: held)]);
  }

  void show(Shelf value) {
    shelf = value;
    _filter();
  }

  /// Opens the group of [item] when the open list does not have it: the next
  /// channels are its neighbours. With [leavesPicks], also from the favourites
  /// and the recent channels: one goes from one to the next there only after
  /// choosing in that list.
  void follow(LibraryChannel item, {bool leavesPicks = false}) {
    final picks =
        shelf.isFavourites || shelf.kind == ShelfKind.history;
    if (_places.containsKey(item.key) && !(picks && leavesPicks)) return;
    // The channel of a hidden group has no other list than these.
    if (_off.contains(item.group)) return;
    show(Shelf.group(item.group));
  }

  void sortBy(ChannelOrder value) {
    order = value;
    _filter();
    _save();
  }

  void _findHidden() => _off = {
        for (final g in _groupSizes.keys)
          if (hides(HiddenGroups.live, g)) g,
      };

  HiddenGroups get _chosen => HiddenGroups(picked ? pickedGroups : hiddenGroups);

  /// A source may leave out the name of a group: nobody can choose it. Once
  /// the person chose among the others, it is not one of those they want.
  bool hides(String kind, SourceGroup group) =>
      _chosen.has(kind, group) != picked ||
      (group.name.isEmpty && _chosen.any(kind, group.source));

  /// The rules of the profile changed while it is open.
  void rule({required bool picked, required bool guarded}) {
    if (picked == _picked && guarded == _guarded) return;
    _picked = picked;
    _guarded = guarded;
    _index();
  }

  bool isGroupHidden(SourceGroup group) => _off.contains(group);

  void setGroupHidden(SourceGroup group, bool hidden) =>
      setGroupsHidden([group], hidden);

  void setAllGroupsHidden(bool hidden) => setGroupsHidden(allGroups, hidden);

  void setGroupsHidden(Iterable<SourceGroup> groups, bool hidden) => hide(
        HiddenGroups.live,
        groups,
        hidden,
        // The groups of a source not read yet are unknown.
        mayHave: (g) => _groupSizes.containsKey(g) || _loaded[g.source] == null,
      );

  /// The groups of films and of series are kept with those of the channels.
  /// [mayHave] is false when a source surely has no such group.
  void hide(
    String kind,
    Iterable<SourceGroup> groups,
    bool hidden, {
    required bool Function(SourceGroup group) mayHave,
  }) {
    for (final group in groups) {
      _chosen.set(kind, group, hidden != picked, sources: [
        for (final s in sources)
          if (mayHave((source: s.id, name: group.name))) s.id,
      ]);
    }
    if (picked) {
      _index();
    } else {
      _findHidden();
      if (_off.contains(shelf.group)) shelf = Shelf.all;
      _filter();
    }
    _save();
  }

  void setChannelHidden(LibraryChannel item, bool hidden) {
    hidden ? hiddenChannels.add(item.key) : hiddenChannels.remove(item.key);
    _filter();
    _save();
  }

  void showHiddenChannels() {
    hiddenChannels.clear();
    _filter();
    _save();
  }

  /// An empty name gives back the name of the source.
  void rename(LibraryChannel item, String name) {
    final chosen = name.trim();
    if (chosen.isEmpty || chosen == item.channel.name) {
      _names.remove(item.key);
    } else {
      _names[item.key] = chosen;
    }
    item.rename(_names[item.key]);
    _filter();
    _save();
  }

  /// The channels of the open shelf, hidden ones included.
  List<LibraryChannel> get wholeShelf => _onShelf().toList();

  Iterable<LibraryChannel> _onShelf() => switch (shelf.kind) {
        ShelfKind.all =>
          _channels.where((c) => !_off.contains(c.group)),
        ShelfKind.favourites => _channels.where(isFavourite),
        ShelfKind.history => recents,
        ShelfKind.group => _channels.where((c) => c.group == shelf.group),
      };

  void _filter() {
    visible = [
      for (final item in _onShelf())
        if (!hiddenChannels.contains(item.key)) item,
    ];
    if (shelf.kind != ShelfKind.history) _sort(visible);
    if (shelf.isFavourites) visible = _arrange(visible);
    _places = {for (final (i, item) in visible.indexed) item.key: i + 1};
    notifyListeners();
  }

  void _sort(List<LibraryChannel> items) {
    switch (order) {
      case ChannelOrder.source:
        break;
      case ChannelOrder.name:
        items.sort((a, b) => a.searchText.compareTo(b.searchText));
      case ChannelOrder.number:
        const last = 1 << 30;
        items.sort((a, b) =>
            (a.channel.number ?? last).compareTo(b.channel.number ?? last));
    }
  }

  bool isFavourite(LibraryChannel item) => _favourites.contains(item.key);

  void toggleFavourite(LibraryChannel item) {
    if (_favourites.remove(item.key)) {
      // The last channel keeps its date: it is still the last one.
      if (item.key != _lastDated) _playedAt.remove(item.key);
      _favouriteOrder.remove(item.key);
    } else {
      _favourites.add(item.key);
      if (hasArrangedFavourites) _favouriteOrder.add(item.key);
      if (item.key == _watched) _playedAt[item.key] = _now;
    }
    _filter();
    _save();
  }

  /// Called at each change of channel.
  void watch(LibraryChannel item) {
    if (item.key == _watched) return;
    _previous = _watched;
    _watched = item.key;
  }

  /// Forgets the recent channels, but the one being watched.
  void clearHistory() {
    _recents.keepOnly(_watched);
    _filter();
    _save();
  }

  /// Called once the person has stayed on the channel.
  void remember(LibraryChannel item) {
    final now = DateTime.now();
    final age = _recents.age(item.key, now);
    // Called again and again while it is watched: no need to write each time.
    if (_recents.keys.firstOrNull == item.key && age! < _fresh) return;
    _recents.add(item.key, now);
    // The order must not move under the finger while history is browsed.
    _save();
  }

  /// The channel to open at the next start, and the one before.
  void rememberLast(LibraryChannel item) {
    final isFirst = _lastChannels.firstOrNull == item.key;
    // Called again and again, as [remember].
    final isDated = _now - (_playedAt[item.key] ?? 0) < _fresh.inMilliseconds;
    if (isFirst && isDated) return;
    if (!isFirst) _lastChannels = [item.key, ..._lastChannels.take(1)];
    // Only the favourites, and the last channel whatever it is.
    _playedAt
      ..removeWhere((key, _) => !_favourites.contains(key))
      ..[item.key] = _now;
    _save();
  }

  int get _now => DateTime.now().millisecondsSinceEpoch;

  void rememberVolume(double value) {
    volume = value;
    _save();
  }

  /// The channel [step] places away in the visible list, around the end.
  LibraryChannel? neighbour(LibraryChannel? from, int step) {
    if (visible.isEmpty) return null;
    final index = visible.indexWhere((item) => item.key == from?.key);
    if (index < 0) return visible.first;
    return visible[(index + step) % visible.length];
  }

  /// A copy of every choice, free to be changed.
  Preferences get preferences => Preferences(
        favourites: {..._favourites},
        favouriteOrder: [..._favouriteOrder],
        hiddenGroups: {...hiddenGroups},
        pickedGroups: {...pickedGroups},
        hiddenChannels: {...hiddenChannels},
        names: {..._names},
        guideOffsets: {..._guideOffsets},
        settings: settings,
        history: [..._recents.keys],
        recentDates: {..._recents.dates},
        lastChannels: [..._lastChannels],
        playedAt: {..._playedAt},
        order: order,
        volume: volume,
        dns: _dns,
      );

  void _save() {
    onSaved?.call();
    unawaited(_store.savePreferences(preferences).catchError((_) {}));
  }

  /// Ends when everything is on the disk.
  Future<void> get settled => Future.wait([_cache.settled, _store.settled]);

  @override
  void dispose() {
    _closed = true;
    _guideRun++;
    _timer?.cancel();
    _patience.reset();
    _missingProgrammes.close();
    super.dispose();
  }
}
