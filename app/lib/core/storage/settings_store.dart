import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/source.dart';
import '../profiles.dart';
import '../settings.dart';
import '../shelf.dart';
import '../sync/account_file.dart';
import 'secret_box.dart';

class Preferences {
  Preferences({
    this.favourites = const {},
    this.favouriteOrder = const [],
    this.hiddenGroups = const {},
    this.pickedGroups,
    this.hiddenChannels = const {},
    this.names = const {},
    this.guideOffsets = const {},
    Settings? settings,
    this.history = const [],
    this.recentDates = const {},
    this.lastChannels = const [],
    this.playedAt = const {},
    this.order = ChannelOrder.source,
    this.volume = 80,
    this.dns,
  }) : settings = settings ?? Settings();

  final Set<String> favourites;

  /// Channel keys, in the order chosen by the person. Empty: none was.
  final List<String> favouriteOrder;

  final Set<String> hiddenGroups;

  /// The only groups to show, for the profiles that work so. Null when the
  /// file is older than this list.
  final Set<String>? pickedGroups;
  final Set<String> hiddenChannels;

  /// Names chosen by the person, by channel key.
  final Map<String, String> names;

  /// Minutes added to the guide, by source.
  final Map<String, int> guideOffsets;
  final Settings settings;

  /// Channel keys, the most recent first.
  final List<String> history;

  /// When each channel of [history] was watched, in milliseconds.
  final Map<String, int> recentDates;

  /// The last channel of this device and the one before, however short.
  final List<String> lastChannels;

  /// When each favourite, and the last channel, was last on the picture, in
  /// milliseconds.
  final Map<String, int> playedAt;
  final ChannelOrder order;
  final double volume;

  /// Who finds the servers, for the whole account: see [dnsIn]. Null
  /// until the person chooses.
  String? dns;

  Preferences withHistory(List<String> value, Map<String, int> dates) =>
      Preferences(
        favourites: favourites,
        favouriteOrder: favouriteOrder,
        hiddenGroups: hiddenGroups,
        pickedGroups: pickedGroups,
        hiddenChannels: hiddenChannels,
        names: names,
        guideOffsets: guideOffsets,
        settings: settings,
        history: value,
        recentDates: dates,
        lastChannels: lastChannels,
        playedAt: playedAt,
        order: order,
        volume: volume,
        dns: dns,
      );
}

/// Files kept next to the application, so that the folder can be moved.
/// Sources are encrypted because they hold passwords.
///
/// The files are shared by the profiles, but for the choices and the videos
/// of each: those of the first profile are where they were before the others.
class SettingsStore {
  SettingsStore(this.folder, this.box, {this.profile = Profile.mainId});

  final Directory folder;
  final SecretBox box;
  final String profile;

  /// Only once this one is [settled]: two never write at the same time.
  SettingsStore of(String profile) =>
      SettingsStore(folder, box, profile: profile);

  /// Writes run one after the other, never two at once on the same file.
  Future<void> _pending = Future.value();

  File get _sources => File(p.join(folder.path, 'sources.dat'));
  File get _plans => File(p.join(folder.path, 'agenda.json'));
  Directory get _others => Directory(p.join(folder.path, 'profils'));
  bool get _isMain => profile == Profile.mainId;
  String get _own => _isMain ? folder.path : p.join(_others.path, profile);
  File get _watching => File(p.join(_own, 'videotheque.json'));
  File get _choices => File(p.join(_own, 'preferences.json'));
  File get _newest => File(p.join(_own, 'derniers.dat'));
  File get _profiles => File(p.join(folder.path, 'profils.dat'));
  File get _account => File(p.join(folder.path, 'compte.dat'));
  File get _site => File(p.join(folder.path, 'site.txt'));
  File get _preferences => File(p.join(folder.path, 'preferences.json'));

  /// Throws a [SecretBoxException] when the folder comes from another PC.
  Future<List<Source>> loadSources() async {
    if (!await _sources.exists()) return [];
    final clear = box.open(await _sources.readAsBytes());
    return [
      for (final item in jsonDecode(utf8.decode(clear)) as List)
        Source.fromJson((item as Map).cast<String, Object?>()),
    ];
  }

  Future<void> saveSources(List<Source> sources) => _write(
        _sources,
        box.seal(utf8.encode(jsonEncode([for (final s in sources) s.toJson()]))),
      );

  /// The last site that was signed in to: kept after signing out. Empty when
  /// there was none.
  String readSite() {
    try {
      return _site.readAsStringSync();
    } on FileSystemException {
      return '';
    }
  }

  Future<void> saveSite(Uri site) => _write(_site, utf8.encode('$site'));

  /// Null without an account, or when the folder comes from another PC.
  AccountFile? readAccount() {
    try {
      final clear = box.open(_account.readAsBytesSync());
      return AccountFile.fromJson(
        (jsonDecode(utf8.decode(clear)) as Map).cast<String, Object?>(),
      );
    } on Object {
      return null;
    }
  }

  Future<void> saveAccount(AccountFile? value) => value != null
      ? _write(_account, box.seal(utf8.encode(jsonEncode(value.toJson()))))
      : _pending = _pending.then((_) async {
          if (await _account.exists()) await _account.delete();
        });

  Future<Preferences> loadPreferences() async {
    try {
      final json = _isMain
          ? await _readMap(_preferences)
          : {
              for (final MapEntry(:key, :value)
                  in (await _readMap(_preferences)).entries)
                if (_shared.contains(key)) key: value,
              ...await _readMap(_choices),
            };
      return Preferences(
        favourites: {...(json['favourites'] as List? ?? []).cast<String>()},
        favouriteOrder: [
          ...(json['favouriteOrder'] as List? ?? []).cast<String>(),
        ],
        hiddenGroups: {
          ...(json['hiddenGroups'] as List? ?? []).cast<String>(),
        },
        pickedGroups: switch (json['pickedGroups']) {
          final List<Object?> saved => {...saved.cast<String>()},
          _ => null,
        },
        hiddenChannels: {
          ...(json['hiddenChannels'] as List? ?? []).cast<String>(),
        },
        names: {...(json['names'] as Map? ?? {}).cast<String, String>()},
        guideOffsets: {
          ...(json['guideOffsets'] as Map? ?? {}).cast<String, int>(),
        },
        settings: Settings(
          (json['settings'] as Map? ?? {}).cast<String, Object?>(),
        ),
        history: [...(json['history'] as List? ?? []).cast<String>()],
        recentDates: {
          ...(json['recentDates'] as Map? ?? {}).cast<String, int>(),
        },
        lastChannels: [
          ...(json['lastChannels'] as List? ?? []).cast<String>(),
        ],
        playedAt: {...(json['playedAt'] as Map? ?? {}).cast<String, int>()},
        order: ChannelOrder.values.asNameMap()[json['order']] ??
            ChannelOrder.source,
        volume: (json['volume'] as num? ?? 80).toDouble().clamp(0, 100),
        dns: json['dns'] as String?,
      );
    } on Object {
      // Missing or damaged preferences must not prevent the start.
      return Preferences();
    }
  }

  static Future<Map<String, Object?>> _readMap(File file) async {
    try {
      return (jsonDecode(await file.readAsString()) as Map).cast();
    } on Object {
      return {};
    }
  }

  /// What the profiles have in common on this device.
  static const _shared = {
    'names',
    'guideOffsets',
    'settings',
    'order',
    'volume',
    'dns',
  };
  String? _sharedSaved;

  Future<void> savePreferences(Preferences value) async {
    final all = {
      'favourites': value.favourites.toList(),
      'favouriteOrder': value.favouriteOrder,
      'hiddenGroups': value.hiddenGroups.toList(),
      'pickedGroups': ?value.pickedGroups?.toList(),
      'hiddenChannels': value.hiddenChannels.toList(),
      'names': value.names,
      'guideOffsets': value.guideOffsets,
      'settings': value.settings.toJson(),
      'history': value.history,
      'recentDates': value.recentDates,
      'lastChannels': value.lastChannels,
      'playedAt': value.playedAt,
      'order': value.order.name,
      'volume': value.volume,
      'dns': value.dns,
    };
    if (_isMain) return _write(_preferences, _bytes(all));
    final shared = {for (final key in _shared) key: all.remove(key)};
    final text = jsonEncode(shared);
    final same = text == _sharedSaved;
    _sharedSaved = text;
    await Future.wait([
      _write(_choices, _bytes(all)),
      if (!same)
        _writeShared(shared).catchError((Object error) {
          // Written with the next change.
          _sharedSaved = null;
          throw error;
        }),
    ]);
  }

  static List<int> _bytes(Object value) => utf8.encode(jsonEncode(value));

  /// The choices of the first profile are in the same file: left as they are.
  Future<void> _writeShared(Map<String, Object?> shared) => _queue(() async {
        var before = const <String, Object?>{};
        if (await _preferences.exists()) {
          // Held by another program, it must not be taken for an empty one.
          final text = await _preferences.readAsString();
          try {
            before = (jsonDecode(text) as Map).cast();
          } on FormatException {
            // Damaged: the account gives the rest back.
          }
        }
        await _replace(_preferences, _bytes({...before, ...shared}));
      });

  /// Null before there were profiles, or when the folder comes from another PC.
  Map<String, Object?>? readProfiles() {
    try {
      final clear = box.open(_profiles.readAsBytesSync());
      return (jsonDecode(utf8.decode(clear)) as Map).cast();
    } on Object {
      return null;
    }
  }

  Future<void> saveProfiles(Map<String, Object?> value) =>
      _write(_profiles, box.seal(utf8.encode(jsonEncode(value))));

  /// Forgets on this device the profiles that are gone.
  Future<void> keepProfiles(Iterable<String> ids) => _queue(() async {
        if (!await _others.exists()) return;
        final kept = {...ids};
        await for (final entry in _others.list()) {
          if (entry is Directory && !kept.contains(p.basename(entry.path))) {
            await entry.delete(recursive: true);
          }
        }
      });

  Future<List<Map<String, Object?>>> loadPlans() async {
    try {
      final json = jsonDecode(await _plans.readAsString()) as List;
      return [for (final item in json) (item as Map).cast<String, Object?>()];
    } on Object {
      return [];
    }
  }

  Future<void> savePlans(List<Map<String, Object?>> plans) =>
      _write(_plans, utf8.encode(jsonEncode(plans)));

  Future<Map<String, Object?>> loadWatching() async {
    try {
      final json = jsonDecode(await _watching.readAsString()) as Map;
      return json.cast<String, Object?>();
    } on Object {
      return {};
    }
  }

  Future<void> saveWatching(Map<String, Object?> value) =>
      _write(_watching, utf8.encode(jsonEncode(value)));

  /// Sealed: some servers put their address in that of the posters.
  Future<Map<String, Object?>> loadNewest() async {
    try {
      final clear = box.open(await _newest.readAsBytes());
      return (jsonDecode(utf8.decode(clear)) as Map).cast();
    } on Object {
      return {};
    }
  }

  Future<void> saveNewest(Map<String, Object?> value) =>
      _write(_newest, box.seal(utf8.encode(jsonEncode(value))));

  Future<void> get settled => _pending;

  Future<void> _write(File file, List<int> bytes) =>
      _queue(() => _replace(file, bytes));

  Future<void> _queue(Future<void> Function() work) {
    final job = _pending.then((_) => work());
    _pending = job.catchError((_) {});
    return job;
  }

  /// Writes aside then renames: a power cut never leaves half a file.
  Future<void> _replace(File file, List<int> bytes) async {
    await file.parent.create(recursive: true);
    final draft = File('${file.path}.tmp');
    await draft.writeAsBytes(bytes, flush: true);
    await draft.rename(file.path);
  }
}
