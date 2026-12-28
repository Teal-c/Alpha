import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';

import 'library.dart';
import 'models/source.dart';
import 'models/title_facts.dart';
import 'models/video_title.dart';
import 'newest_titles.dart';
import 'search.dart';
import 'sources/source_exception.dart';
import 'sources/xtream_client.dart';
import 'storage/facts_cache.dart';
import 'storage/settings_store.dart';
import 'storage/title_cache.dart';
import 'title_facts_book.dart';
import 'title_sheets.dart';
import 'watching.dart';

export 'models/title_facts.dart';
export 'models/video_title.dart';
export 'watching.dart';

enum TitleShelfKind { resume, list, latest, all, group }

typedef TitleShelf = ({TitleShelfKind kind, SourceGroup? group});

const allTitles = (kind: TitleShelfKind.all, group: null);

typedef ClientFactory = XtreamClient Function(Source source);

/// Films and series of the Xtream sources, asked for when first opened.
class Catalogue extends ChangeNotifier {
  /// The name the person gave to the source of [title].
  String sourceName(VideoTitle title) =>
      _library.sources
          .where((s) => s.id == title.sourceId)
          .firstOrNull
          ?.name ??
      'la source';

  Catalogue(this._library, this._store, {ClientFactory? clientOf})
      : watching = Watching(_store),
        _cache = TitleCache(_store.folder, _store.box),
        _facts = TitleFactsBook(FactsCache(_store.folder, _store.box)),
        clientOf = clientOf ?? _client {
    _library.addListener(_followHidden);
  }

  static const _mostLatest = 200;
  static const _mostNewest = 20;
  static const _age = Duration(hours: 12);

  final Library _library;
  final SettingsStore _store;
  final ClientFactory clientOf;
  final Watching watching;
  final TitleCache _cache;
  final TitleFactsBook _facts;
  late final _sheets = TitleSheets(_cache, _askSheet);
  final _titles = <TitleKind, List<VideoTitle>>{};
  final _loadedAt = <TitleKind, (DateTime, String)>{};
  final _loading = <TitleKind>{};
  Map<String, VideoTitle> _byKey = const {};
  final _groups = <TitleKind, Map<SourceGroup, int>>{};
  Set<String> _hidden = const {};
  late bool _wasPicked = picked;
  Map<TitleKind, Set<SourceGroup>> _off = const {};
  Map<TitleKind, NewestTitles>? _kept;

  /// What was kept left out the groups hidden then.
  bool _choseGroups = false;
  final _newest = <TitleKind, List<VideoTitle>>{};
  Set<String> _newestFrom = const {};

  TitleKind kind = TitleKind.film;
  TitleShelf shelf = allTitles;
  List<TitleShelf> shelves = const [];
  List<VideoTitle> visible = const [];
  bool failed = false;

  /// True while showing the list of the person, films and series together.
  bool mine = false;
  bool _closed = false;

  /// Whatever the age of what the disk has.
  Set<TitleKind> _asksAgain = {};

  /// See [Library.picked] and [Library.guarded].
  bool get picked => _library.picked;
  bool get guarded => _library.guarded;
  bool get available => videoSources.isNotEmpty;
  bool get loading => mine ? _loading.isNotEmpty : _loading.contains(kind);

  /// Those with films and series.
  Iterable<Source> get videoSources =>
      _library.sources.where((s) => s.kind == SourceKind.xtream);

  static XtreamClient _client(Source source) => XtreamClient(
        XtreamAccount(
          server: source.location,
          username: source.username,
          password: source.password,
        ),
        timeout: const Duration(seconds: 60),
      );

  Future<void> open(TitleKind value) async {
    if (mine || value != kind || visible.isEmpty) {
      mine = false;
      kind = value;
      shelf = allTitles;
    }
    await watching.start();
    _arrange();
    await load(value);
  }

  Future<void> openMine() async {
    mine = true;
    await watching.start();
    _arrange();
    await loadAll();
  }

  Future<void> loadAll() => Future.wait(TitleKind.values.map(load));

  /// For the home page: what was kept the last time, then what the sources say
  /// when that is old.
  Future<void> openNewest() async {
    await watching.start();
    if (_kept == null) {
      final saved = await _store.loadNewest();
      _kept ??= {
        for (final kind in TitleKind.values)
          kind: ?NewestTitles.read(kind, saved[kind.name]),
      };
      _arrange();
    }
    await Future.wait([
      for (final kind in TitleKind.values)
        if (_titles.containsKey(kind) || !_isKept(kind)) load(kind),
    ]);
  }

  /// The pages of the list and of what is being watched, before they are
  /// opened: they then show at once.
  Future<void> prepareSheets() async {
    await watching.start();
    if (_closed) return;
    final sources = {for (final s in videoSources) s.id};
    _sheets.prepare(
      [
        for (final key in {...watching.started, ...watching.list})
          if (VideoTitle.ofKey(key) case final title?
              when sources.contains(title.sourceId))
            title,
      ],
      arrange,
    );
  }

  /// The person is on [title], or on none.
  void glance(VideoTitle? title) {
    _sheets.glance(title);
    _facts.glance(title == null ? null : _numbered(title));
  }

  /// Ends when everything is on the disk.
  Future<void> get settled => _cache.settled;

  bool _isKept(TitleKind kind) {
    final kept = _kept?[kind];
    if (kept == null ||
        _choseGroups ||
        _asksAgain.contains(kind) ||
        DateTime.now().difference(kept.askedAt) >= _age) {
      return false;
    }
    // Fewer than there could be: some of their groups were hidden since.
    final enough = min(_mostNewest, kept.titles.length);
    return setEquals(kept.sources, {for (final s in videoSources) s.id}) &&
        newest(kind).length >= enough;
  }

  /// The titles added last, without those of the hidden groups. As they were
  /// kept until the sources answer.
  List<VideoTitle> newest(TitleKind kind) {
    final sources = {for (final s in videoSources) s.id};
    if (!setEquals(sources, _newestFrom)) {
      _newest.clear();
      _newestFrom = sources;
    }
    final titles = switch (_titles[kind]) {
      final found? when found.isNotEmpty => found,
      _ => _kept?[kind]?.titles ?? const <VideoTitle>[],
    };
    return _newest[kind] ??= _lastOf(titles, _mostNewest);
  }

  /// The [most] added last. A catalogue may have a hundred thousand titles:
  /// they are not sorted for the few that are shown.
  List<VideoTitle> _lastOf(List<VideoTitle> titles, int most) {
    final sources = {for (final s in videoSources) s.id};
    int order(VideoTitle a, VideoTitle b) {
      final dates = b.added.compareTo(a.added);
      return dates != 0 ? dates : a.name.compareTo(b.name);
    }

    final last = <VideoTitle>[];
    for (final title in titles) {
      if (last.length == most && order(title, last.last) >= 0) continue;
      if (!sources.contains(title.sourceId) ||
          isHidden(title.kind, title.sourceGroup)) {
        continue;
      }
      if (last.length == most) last.removeLast();
      final place = last.indexWhere((t) => order(title, t) < 0);
      last.insert(place < 0 ? last.length : place, title);
    }
    return last;
  }

  bool isLoading(TitleKind kind) => _loading.contains(kind);
  bool get loadingAny => _loading.isNotEmpty;

  /// Null when no source has it, or before the catalogue is loaded.
  VideoTitle? titleOf(String key) {
    final title = _byKey[key];
    return title == null || !_isAllowed(title) ? null : title;
  }

  /// With ticked groups, nothing exists out of them.
  bool _isAllowed(VideoTitle title) =>
      !picked || !isHidden(title.kind, title.sourceGroup);

  /// The name of the source of a title or of a group, when there are several.
  String? nameAmongSources(String sourceId) =>
      _library.nameAmongSources(sourceId);

  bool isHidden(TitleKind kind, SourceGroup group) =>
      _library.hides(kind.name, group);

  void setHidden(TitleKind kind, Iterable<SourceGroup> groups, bool hidden) {
    final known = {for (final g in _groups[kind]?.keys ?? <SourceGroup>[]) g.source};
    _library.hide(
      kind.name,
      groups,
      hidden,
      mayHave: (g) =>
          (_groups[kind]?.containsKey(g) ?? false) || !known.contains(g.source),
    );
  }

  /// Every group, hidden ones included.
  List<SourceGroup> groupsOf(TitleKind kind) => [
        for (final g in _groups[kind]?.keys ?? <SourceGroup>[])
          if (g.name.isNotEmpty) g,
      ];

  int sizeOf(TitleKind kind, SourceGroup group) => _groups[kind]?[group] ?? 0;

  /// How many groups of [source] are ticked when only those are shown, hidden
  /// otherwise.
  int chosenCount(TitleKind kind, String source) => _groups.containsKey(kind)
      ? groupsOf(kind)
          .where((g) => g.source == source && isHidden(kind, g) != picked)
          .length
      : HiddenGroups(picked ? _library.pickedGroups : _library.hiddenGroups)
          .count(kind.name, source);

  void _followHidden() {
    final chosen = picked ? _library.pickedGroups : _library.hiddenGroups;
    if (picked == _wasPicked && setEquals(chosen, _hidden)) return;
    _choseGroups = _choseGroups || _kept != null;
    _wasPicked = picked;
    _hidden = {...chosen};
    _arrange();
  }

  bool _isShown(VideoTitle title) =>
      _isAllowed(title) &&
      !(_off[title.kind]?.contains(title.sourceGroup) ?? false);

  /// The person wants what there is now.
  Future<void> refresh() async {
    _loadedAt.clear();
    _asksAgain = {...TitleKind.values};
    await Future.wait(_titles.keys.toList().map(load));
  }

  /// What the last start left on the disk. Asked again only if it is old or
  /// if it comes from other sources.
  Future<void> _open(TitleKind value, List<Source> sources) async {
    final saved = await _cache.load(value);
    if (saved == null || _closed || _titles.containsKey(value)) return;
    final here = {for (final s in sources) s.id: TitleCache.placeOf(s)};
    _take(value, [
      for (final title in saved.titles)
        if (here[title.sourceId] == saved.sources[title.sourceId]) title,
    ]);
    if (mapEquals(here, saved.sources) && !_asksAgain.contains(value)) {
      _loadedAt[value] = (saved.time, _namesOf(sources));
    }
    _arrange();
  }

  /// Another address or password: asked again.
  static String _namesOf(List<Source> sources) =>
      '${[for (final s in sources) identityHashCode(s)]}';

  void _take(TitleKind value, List<VideoTitle> found) {
    _titles[value] = found;
    final groups = _groups[value] = {};
    for (final title in found) {
      groups.update(title.sourceGroup, (n) => n + 1, ifAbsent: () => 1);
    }
    _byKey = {
      for (final titles in _titles.values)
        for (final title in titles) title.key: title,
    };
  }

  /// Keeps what is known unless it is old or the sources changed.
  Future<void> load(TitleKind value) async {
    final sources = videoSources.toList();
    final names = _namesOf(sources);
    if (!_titles.containsKey(value) && sources.isNotEmpty) {
      if (!_loading.add(value)) return;
      _changed();
      await _open(value, sources);
      _loading.remove(value);
      if (_closed) return;
      _changed();
    }
    final last = _loadedAt[value];
    final fresh = last != null &&
        last.$2 == names &&
        DateTime.now().difference(last.$1) < _age;
    if (fresh || !_loading.add(value)) return;
    failed = false;
    _changed();
    final found = <VideoTitle>[];
    var missing = 0;
    for (final source in sources) {
      try {
        found.addAll(await _ask(source, (c) => c.titles(source.id, value)));
      } on SourceException {
        missing++;
        // A source that fails keeps the titles it had.
        found.addAll((_titles[value] ?? const <VideoTitle>[])
            .where((t) => t.sourceId == source.id));
      }
    }
    _loading.remove(value);
    _take(value, found);
    if (missing == 0) {
      _loadedAt[value] = (DateTime.now(), names);
      _asksAgain.remove(value);
    }
    if (value == kind) failed = missing > 0 && found.isEmpty;
    _arrange();
    // Another profile has the files now.
    if (missing == 0 && !_closed) {
      _cache.keepOnly(
        value,
        {for (final t in found) t.key},
        {for (final s in sources) s.id},
      );
      _cache.save(value, (
        time: DateTime.now(),
        sources: {for (final s in sources) s.id: TitleCache.placeOf(s)},
        titles: found,
      ));
      (_kept ??= {})[value] = NewestTitles(
        _lastOf(found, NewestTitles.most),
        DateTime.now(),
        {for (final s in sources) s.id},
      );
      unawaited(_store.saveNewest({
        for (final MapEntry(:key, :value) in _kept!.entries)
          key.name: value.toJson(),
      }).catchError((_) {}));
    }
  }

  Future<T> _ask<T>(
    Source source,
    Future<T> Function(XtreamClient client) question,
  ) async {
    final client = clientOf(source);
    try {
      return await question(client);
    } finally {
      client.close();
    }
  }

  void show(TitleShelf value) {
    shelf = value;
    _arrange();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  /// The lists again, after a change of what was seen.
  void arrange() {
    if (!_closed) _arrange();
  }

  void _arrange() {
    _newest.clear();
    _off = {
      for (final kind in TitleKind.values)
        kind: {
          for (final g in _groups[kind]?.keys ?? <SourceGroup>[])
            if (isHidden(kind, g)) g,
        },
    };
    if (mine) {
      shelf = (kind: TitleShelfKind.list, group: null);
      shelves = [shelf];
      visible = _on(shelf, [
        for (final titles in _titles.values) ...titles.where(_isAllowed),
      ]);
      return _changed();
    }
    final titles = [...?_titles[kind]?.where(_isAllowed)];
    shelves = [
      for (final kind in TitleShelfKind.values)
        if (kind != TitleShelfKind.group) (kind: kind, group: null),
      for (final group in groupsOf(kind))
        if (!_off[kind]!.contains(group))
          (kind: TitleShelfKind.group, group: group),
    ];
    if (!shelves.contains(shelf)) shelf = allTitles;
    visible = _on(shelf, titles);
    _changed();
  }

  List<VideoTitle> _on(TitleShelf shelf, List<VideoTitle> titles) {
    List<VideoTitle> kept(Iterable<String> keys) {
      final byKey = {for (final t in titles) t.key: t};
      return [for (final key in keys) ?byKey[key]];
    }

    return switch (shelf.kind) {
      TitleShelfKind.all => titles.where(_isShown).toList(),
      TitleShelfKind.resume => [
          for (final title in kept(watching.started))
            if (!_isOver(title)) title,
        ],
      TitleShelfKind.list => kept(watching.list),
      TitleShelfKind.group => [
          for (final t in titles)
            if (t.sourceGroup == shelf.group) t,
        ],
      TitleShelfKind.latest => ([...titles.where(_isShown)]
            ..sort((a, b) => b.added.compareTo(a.added)))
          .take(_mostLatest)
          .toList(),
    };
  }

  void toggleList(VideoTitle title) {
    watching.toggle(title.key);
    _arrange();
  }

  /// Takes the list and the positions of the account.
  void adopt(Set<String> list, Map<String, Watched?> watched) {
    watching.adopt(list, watched);
    _arrange();
  }

  List<VideoTitle> find(String text) {
    final query = fold(text.trim());
    if (query.isEmpty) return const [];
    return [
      for (final titles in _titles.values)
        for (final title in titles)
          if (_isShown(title) && matches(title.searchText, query)) title,
    ];
  }

  Future<List<String>> groupNames(Source source, TitleKind kind) =>
      _ask(source, (client) => client.groupNames(kind));

  Future<TitleDetails> details(VideoTitle title) => _sheets.of(title);

  /// What this device already knows, without the network.
  Future<TitleDetails?> knownDetails(VideoTitle title) => _sheets.known(title);

  /// The details as they are now, or null when they are recent enough.
  Future<TitleDetails?> newDetails(VideoTitle title) async =>
      _sheets.isOld(title) ? await _sheets.ask(title) : null;

  set asksFacts(AskFacts ask) => _facts.ask = ask;

  /// What TMDB said of it, from this device.
  Future<TitleFacts?> knownFacts(VideoTitle title) =>
      _facts.known(_numbered(title));

  /// What TMDB says now, or null when there is nothing new.
  Future<TitleFacts?> newFacts(VideoTitle title) =>
      _facts.renewed(_numbered(title));

  /// One from before the catalogue came does not have its number yet.
  VideoTitle _numbered(VideoTitle title) =>
      title.tmdbId > 0 ? title : titleOf(title.key) ?? title;

  Future<TitleDetails> _askSheet(VideoTitle title) async {
    final source = videoSources.where((s) => s.id == title.sourceId).firstOrNull;
    if (source == null) throw const SourceException(SourceFailure.unreachable);
    return _ask(source, (client) => client.details(title));
  }

  /// Every episode was seen: nothing to go on with, until a new one comes.
  bool _isOver(VideoTitle title) {
    final episodes = _sheets[title.key]?.episodes ?? const [];
    return episodes.isNotEmpty &&
        episodes.every(
          (e) =>
              watching.of('${title.sourceId}/episode:${e.id}')?.finished ??
              false,
        );
  }

  /// What to play for a title, or null when its source is gone.
  Feature? feature(VideoTitle title, [Episode? episode]) {
    final source = videoSources.where((s) => s.id == title.sourceId).firstOrNull;
    if (source == null) return null;
    final account = XtreamAccount(
      server: source.location,
      username: source.username,
      password: source.password,
    );
    return Feature(
      key: episode == null
          ? title.key
          : '${title.sourceId}/episode:${episode.id}',
      title: title,
      episode: episode,
      url: episode == null
          ? account.video('movie', title.id, title.extension)
          : account.video('series', episode.id, episode.extension),
    );
  }

  Feature? after(Feature feature) => beside(feature, 1);

  /// The episode [step] further, or null at the ends and for a film.
  Feature? beside(Feature feature, int step) {
    final episodes = _sheets[feature.title.key]?.episodes ?? const [];
    final index = episodes.indexWhere((e) => e.id == feature.episode?.id);
    if (index < 0) return null;
    final other = index + step;
    if (other < 0 || other >= episodes.length) return null;
    return this.feature(feature.title, episodes[other]);
  }

  /// The episode to go on with: the one left halfway, or the next one that was
  /// not seen.
  Episode? nextEpisode(VideoTitle title, List<Episode> episodes) {
    final last = watching.lastOf(title.key);
    final index = episodes.indexWhere(
      (e) => '${title.sourceId}/episode:${e.id}' == last?.key,
    );
    if (index < 0) return episodes.firstOrNull;
    if (!last!.finished) return episodes[index];
    bool isNew(Episode e) =>
        !(watching.of('${title.sourceId}/episode:${e.id}')?.finished ?? false);
    return episodes.skip(index + 1).where(isNew).firstOrNull ??
        // Only marked: what comes before may still be to see.
        (last.marked ? episodes.where(isNew).firstOrNull : null) ??
        episodes[index];
  }

  @override
  void dispose() {
    _closed = true;
    _sheets.close();
    _facts.close();
    _library.removeListener(_followHidden);
    super.dispose();
  }
}
