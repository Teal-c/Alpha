import '../agenda.dart';
import '../catalogue.dart';
import '../library.dart';
import '../models/source.dart';
import '../profiles.dart';
import '../storage/settings_store.dart';
import 'group_lists.dart';

typedef EntryKey = ({String collection, String key});

/// What follows the person from one device to another, as separate entries.
/// The settings of the screen, the volume and the reminders stay here; of the
/// settings, only the DNS follows.
///
/// The sources, the names and the profiles are common. The rest belongs to one
/// profile: the first one has the names used before there were others, which
/// older versions go on with; another has "@id/favourite". The same rules are
/// in the pages: site/web/profiles.js.
class SharedEntries {
  SharedEntries(
    this._library,
    this._catalogue,
    this._agenda,
    this.groups,
    this._profiles, [
    this._profile = Profile.mainId,
  ]);

  static const _source = 'source';
  static const _favourite = 'favourite';

  /// Apart from the favourites, which older versions read.
  static const _favouriteOrder = 'favouriteOrder';
  static const hiddenGroup = 'hiddenGroup';

  /// The ticked groups, for the profiles that show nothing else.
  static const _shownGroup = 'shownGroup';
  static const _hiddenChannel = 'hiddenChannel';
  static const _name = 'name';
  static const _offset = 'offset';

  /// Never removed once it is there: the DNS of the device is a choice too.
  static const _dns = 'dns';
  static const _history = 'history';

  /// Apart from the list, which older versions read.
  static const _recentDates = 'recentDates';
  static const _playedAt = 'playedAt';
  static const _list = 'list';
  static const _watched = 'watched';
  static const _groupNames = 'groupNames';
  static const _profileEntry = 'profile';

  final Library _library;
  final Catalogue _catalogue;
  final Agenda _agenda;
  final GroupLists groups;
  final Profiles _profiles;

  /// The profile that is open.
  final String _profile;

  static const _choices = {
    _favourite,
    _favouriteOrder,
    hiddenGroup,
    _shownGroup,
    _hiddenChannel,
    _history,
    _recentDates,
    _playedAt,
  };
  static const _videos = {_list, _watched};
  static const _common = {_name, _offset, _dns};

  static bool _isPersonal(String collection) =>
      _choices.contains(collection) || _videos.contains(collection);

  /// How the account calls a [collection] of a profile.
  static String nameIn(String profile, String collection) =>
      profile == Profile.mainId ? collection : '@$profile/$collection';

  static bool isOf(String profile, EntryKey entry) =>
      entry.collection.startsWith('@$profile/');

  /// True for what the versions before the profiles did not understand.
  static bool isOfProfiles(EntryKey entry) =>
      entry.collection.startsWith('@') || entry.collection == _profileEntry;

  String _own(String collection) => nameIn(_profile, collection);

  /// The collection of an entry, whatever the profile that is open.
  String _bare(EntryKey entry) => isOf(_profile, entry)
      ? entry.collection.substring(_profile.length + 2)
      : entry.collection;

  /// True for what belongs to a profile that is not open.
  bool isElsewhere(EntryKey entry) => entry.collection.startsWith('@')
      ? !isOf(_profile, entry)
      : _profile != Profile.mainId && _isPersonal(entry.collection);

  Map<EntryKey, Object> read() {
    final choices = _library.preferences;
    final here = {
      for (final s in _library.sources) if (!_travels(s)) s.id,
    };
    return {
      for (final source in _library.sources)
        if (_travels(source))
          (collection: _source, key: source.id): source.toJson()..remove('id'),
      for (final MapEntry(:key, :value) in choices.names.entries)
        if (!here.contains(_sourceIn(key))) (collection: _name, key: key): value,
      for (final MapEntry(:key, :value) in choices.guideOffsets.entries)
        if (!here.contains(key)) (collection: _offset, key: key): value,
      (collection: _dns, key: ''): ?choices.dns,
      for (final MapEntry(:key, :value) in groups.parts.entries)
        (collection: _groupNames, key: key): value,
      for (final MapEntry(:key, :value) in _profiles.entries.entries)
        (collection: _profileEntry, key: key): value,
      // Removed elsewhere while it is open here, it must not come back.
      if (_profiles.has(_profile)) ..._readOwn(choices, here),
    };
  }

  static String _sourceIn(String key) => key.split('/').first;

  Map<EntryKey, Object> _readOwn(Preferences choices, Set<String> here) {
    final watching = _catalogue.watching;
    bool shared(String key) => !here.contains(_sourceIn(key));
    return {
      for (final key in choices.favourites.where(shared))
        (collection: _own(_favourite), key: key): true,
      if (choices.favouriteOrder.any(shared))
        (collection: _own(_favouriteOrder), key: ''):
            choices.favouriteOrder.where(shared).toList(),
      for (final (collection, groups) in [
        (hiddenGroup, choices.hiddenGroups),
        (_shownGroup, choices.pickedGroups ?? const <String>{}),
      ])
        for (final group in groups)
          if (!here.contains(HiddenGroups.sourceOf(group)))
            (collection: _own(collection), key: group): true,
      for (final key in choices.hiddenChannels.where(shared))
        (collection: _own(_hiddenChannel), key: key): true,
      if (choices.history.any(shared))
        (collection: _own(_history), key: ''): choices.history.where(shared).toList(),
      if (choices.recentDates.keys.any(shared))
        (collection: _own(_recentDates), key: ''): {
          for (final MapEntry(:key, :value) in choices.recentDates.entries)
            if (shared(key)) key: value,
        },
      for (final MapEntry(:key, :value) in choices.playedAt.entries)
        if (shared(key)) (collection: _own(_playedAt), key: key): value,
      for (final key in watching.list.where(shared))
        (collection: _own(_list), key: key): true,
      for (final watched in watching.all)
        if (shared(watched.key))
          (collection: _own(_watched), key: watched.key): watched.toJson(),
    };
  }

  /// The entries whose loss shows that a file of this device is gone.
  late final _files = [
    {_source},
    {..._choices.map(_own)},
    // In the file of the first profile, whoever is there.
    _common,
    {..._videos.map(_own)},
    {_profileEntry},
  ];

  /// False for what only a newer version understands, or belongs to a profile
  /// that is not open: left as it is.
  bool isKnown(EntryKey entry) =>
      entry.collection == _groupNames ||
      _files.any((file) => file.contains(entry.collection));

  /// True when this device cannot say whether the entry still counts.
  bool isUnsure(EntryKey entry) =>
      entry.collection == _groupNames && groups.isUnsure(entry.key);

  /// The start of the keys of a list of groups.
  static bool isGroupList(EntryKey entry, String prefix) =>
      entry.collection == _groupNames && entry.key.startsWith(prefix);

  /// True when nothing is left of a file that had entries of the account.
  bool missesFileOf(Iterable<EntryKey> known) {
    final here = {for (final entry in read().keys) entry.collection};
    final there = {for (final entry in known) entry.collection};
    return _files.any(
      (file) => file.any(there.contains) && !file.any(here.contains),
    );
  }

  /// A file of this device means nothing elsewhere.
  static bool _travels(Source source) => source.kind != SourceKind.m3uFile;

  /// When the person made this change, if the entry says it.
  static DateTime? dateOf(EntryKey key, Object? value) =>
      key.collection.split('/').last == _watched && value is Map
          ? DateTime.fromMillisecondsSinceEpoch(value['when'] as int)
          : null;

  /// Takes the changes made elsewhere. A null value removes the entry.
  Future<void> apply(Map<EntryKey, Object?> changes) async {
    if (changes.isEmpty) return;
    final choices = _library.preferences;
    final sources = {for (final s in _library.sources) s.id: s};
    var history = choices.history;
    var dates = choices.recentDates;
    final list = {..._catalogue.watching.list};
    final watched = <String, Watched?>{};
    final profiles = <String, Profile?>{};

    void put(Set<String> set, String key, Object? value) =>
        value == null ? set.remove(key) : set.add(key);

    for (final MapEntry(key: entry, :value) in changes.entries) {
      final key = entry.key;
      try {
        switch (_bare(entry)) {
          case _source when value == null:
            sources.remove(key);
          case _source:
            sources[key] = Source.fromJson(
              {...(value! as Map).cast<String, Object?>(), 'id': key},
            );
          case _favourite:
            put(choices.favourites, key, value);
          case _favouriteOrder:
            final order = (value as List? ?? const []).cast<String>().toList();
            choices.favouriteOrder
              ..clear()
              ..addAll(order);
          case hiddenGroup:
            put(choices.hiddenGroups, key, value);
          case _shownGroup:
            put(choices.pickedGroups!, key, value);
          case _hiddenChannel:
            put(choices.hiddenChannels, key, value);
          case _name when value == null:
            choices.names.remove(key);
          case _name:
            choices.names[key] = value! as String;
          case _offset when value == null:
            choices.guideOffsets.remove(key);
          case _offset:
            choices.guideOffsets[key] = value! as int;
          case _dns:
            choices.dns = value as String?;
          case _history:
            history = (value as List? ?? const []).cast<String>();
          case _recentDates:
            dates = {...(value as Map? ?? const {}).cast<String, int>()};
          case _playedAt when value == null:
            choices.playedAt.remove(key);
          case _playedAt:
            choices.playedAt[key] = value! as int;
          case _list:
            put(list, key, value);
          case _groupNames:
            groups.adopt(key, value);
          case _watched:
            watched[key] = value == null
                ? null
                : Watched.fromJson(key, (value as Map).cast<String, Object?>());
          case _profileEntry:
            profiles[key] = value == null
                ? null
                : Profile.fromJson(key, (value as Map).cast<String, Object?>());
        }
      } on Object {
        // Written by a newer version: the other entries still count.
        continue;
      }
    }
    // A film that goes on elsewhere comes often: the channels stay as they are.
    final touched = {...changes.keys.map(_bare)};
    if (_videos.any(touched.contains)) _catalogue.adopt(list, watched);
    if ({_source, ..._choices, ..._common}.any(touched.contains)) {
      await _library.adopt(
        sources.values.toList(),
        choices.withHistory(history, dates),
      );
    }
    if (profiles.isNotEmpty) _profiles.adopt(profiles);
  }

  /// The same account typed here and on the web is one source: keeps what the
  /// person chose here under the name used by the account.
  Future<void> joinSources(Iterable<Source> remote) async {
    String address(Source s) =>
        '${s.kind.name}|${s.location.trim().toLowerCase().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/+$'), '')}|${s.username}';
    final known = {for (final s in _library.sources) s.id};
    for (final there in remote) {
      if (known.contains(there.id)) continue;
      final here = _library.sources
          .where((s) => address(s) == address(there))
          .firstOrNull;
      if (here == null) continue;
      await _library.moveSource(here, there);
      _catalogue.watching.moveSource(here.id, there.id);
      _agenda.moveSource(here.id, there.id);
    }
  }

  static Source? sourceOf(EntryKey entry, Object? value) {
    if (entry.collection != _source || value is! Map) return null;
    try {
      return Source.fromJson({...value.cast<String, Object?>(), 'id': entry.key});
    } on Object {
      return null;
    }
  }
}
