import 'dart:async';

import 'package:flutter/foundation.dart';

import 'storage/settings_store.dart';

/// When the code of a profile is asked for.
enum CodeUse {
  enter,
  leave,
  both;

  bool get toEnter => this != leave;
  bool get toLeave => this != enter;
}

/// Someone of the house, with their own favourites, history, list and groups.
/// The sources are shared.
class Profile {
  const Profile({
    required this.id,
    required this.name,
    this.picked = false,
    this.tone = 0,
    this.code,
    this.use = CodeUse.leave,
  });

  /// Throws when a newer version wrote something else.
  factory Profile.fromJson(String id, Map<String, Object?> json) => Profile(
        id: id,
        name: json['name']! as String,
        picked: json['child'] == true,
        tone: json['tone'] as int? ?? 0,
        code: json['code'] as String?,
        use: CodeUse.values.asNameMap()[json['asks']] ?? CodeUse.leave,
      );

  /// The profile that has what the account had before there were several.
  static const mainId = 'main';
  static const _first = Profile(id: mainId, name: 'Principal');

  final String id;
  final String name;

  /// Shows only the groups that are ticked, instead of all but the hidden
  /// ones: a group that the source adds stays away.
  final bool picked;

  /// Which colour, among [Profiles.tones]: that of the whole interface.
  final int tone;

  /// Four digits, or null: a code is never required.
  final String? code;
  final CodeUse use;

  bool get isMain => id == mainId;
  bool get asksToEnter => code != null && use.toEnter;

  /// The settings are then behind the code too: they could take it away.
  bool get asksToLeave => code != null && use.toLeave;

  Profile withName(String value) => _with(name: value);
  Profile withTone(int value) => _with(tone: value);
  Profile withPicked(bool value) => _with(picked: value);
  Profile withUse(CodeUse value) => _with(use: value);
  Profile withCode(String? value) => _with(code: (value,));

  Profile _with({
    String? name,
    bool? picked,
    int? tone,
    (String?,)? code,
    CodeUse? use,
  }) =>
      Profile(
        id: id,
        name: name ?? this.name,
        picked: picked ?? this.picked,
        tone: tone ?? this.tone,
        code: code == null ? this.code : code.$1,
        use: use ?? this.use,
      );

  /// "child" is the older name of [picked].
  Map<String, Object?> toJson() => {
        'name': name,
        'child': picked,
        'tone': tone,
        if (code != null) ...{'code': code, 'asks': use.name},
      };
}

/// The profiles of the account, as this device knows them.
class Profiles extends ChangeNotifier {
  /// Read at once: the first page already depends on them.
  Profiles(this._store) {
    final saved = _store.readProfiles();
    if (saved == null) return;
    try {
      _read(saved);
    } on Object {
      // Damaged: the account gives them back.
      _byId = {};
      return;
    }
    clean();
  }

  static const most = 8;
  static const tones = 6;

  final SettingsStore _store;
  Map<String, Profile> _byId = {};
  String _last = Profile.mainId;

  /// True once the last one was left with its code. Never written: it only
  /// counts for the choice that follows, not after Alpha was closed.
  bool _left = false;

  static const _mostTries = 5;
  static const _rest = Duration(seconds: 30);
  int _tries = 0;
  DateTime? _restsUntil;

  /// Told when something changes here, to send it to the account.
  void Function()? onSaved;

  void _read(Map<String, Object?> saved) {
    _byId = {
      for (final MapEntry(:key, :value)
          in (saved['profiles']! as Map).cast<String, Object?>().entries)
        key: Profile.fromJson(key, (value! as Map).cast()),
    };
    _last = saved['last'] as String? ?? Profile.mainId;
  }

  /// The first one, then the others from the oldest.
  List<Profile> get all => [
        _byId[Profile.mainId] ?? Profile._first,
        for (final id in _byId.keys.toList()..sort())
          if (id != Profile.mainId) _byId[id]!,
      ];

  bool get areSeveral => all.length > 1;

  /// True when something is asked before a profile opens.
  bool get asks => areSeveral || all.first.asksToEnter;
  bool has(String id) => id == Profile.mainId || _byId.containsKey(id);

  /// The one opened last on this device, or the first when it is gone.
  Profile get last => of(_last);
  Profile of(String id) => _byId[id] ?? all.first;

  /// The profile that nobody left with its code: closing Alpha is not a way
  /// out of it.
  Profile? get _held {
    final last = _byId[_last];
    return last != null && last.asksToLeave && !_left ? last : null;
  }

  /// Those whose code is needed before [profile] opens.
  List<Profile> locksOf(Profile profile) {
    final held = _held?.id == profile.id ? null : _held;
    return [
      ?held,
      // The same digits are not asked twice.
      if (profile.asksToEnter && held?.code != profile.code) profile,
    ];
  }

  /// What the account keeps, by profile.
  Map<String, Object> get entries =>
      {for (final p in _byId.values) p.id: p.toJson()};

  /// How long to wait after too many wrong codes, or null.
  Duration? get rest {
    final left = _restsUntil?.difference(DateTime.now());
    return left == null || left.isNegative ? null : left;
  }

  bool opens(Profile profile, String typed) {
    if (rest != null) return false;
    if (typed == of(profile.id).code) {
      _tries = 0;
      return true;
    }
    if (++_tries == _mostTries) {
      _tries = 0;
      _restsUntil = DateTime.now().add(_rest);
    }
    return false;
  }

  /// The files of the profiles that are gone, once none of them is open.
  void clean() =>
      unawaited(_store.keepProfiles(_byId.keys).catchError((_) {}));

  void opened(String id) {
    _last = id;
    _left = false;
    _save();
  }

  /// The open profile lets go: its code was typed, or it has none to leave.
  void left() => _left = true;

  /// Nobody chose another one: the last one is locked again.
  void stay() {
    _left = false;
    notifyListeners();
  }

  Profile add(String name) {
    final used = {for (final p in all) p.tone};
    final profile = Profile(
      id: DateTime.now().millisecondsSinceEpoch.toRadixString(36),
      name: name,
      tone: Iterable<int>.generate(tones)
          .firstWhere((t) => !used.contains(t), orElse: () => all.length % tones),
    );
    put(profile);
    return profile;
  }

  void put(Profile profile) {
    _byId[profile.id] = profile;
    _told();
  }

  void remove(Profile profile) {
    if (profile.isMain) return;
    _byId.remove(profile.id);
    _told();
  }

  void _told() {
    _save();
    onSaved?.call();
    notifyListeners();
  }

  /// Takes what changed in the account. A null profile is gone.
  void adopt(Map<String, Profile?> profiles) {
    for (final MapEntry(:key, :value) in profiles.entries) {
      value == null ? _byId.remove(key) : _byId[key] = value;
    }
    _save();
    notifyListeners();
  }

  void _save() => unawaited(_store.saveProfiles({
        'profiles': entries,
        'last': _last,
      }).catchError((_) {}));

  Future<void> get settled => _store.settled;
}
