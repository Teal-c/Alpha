import 'dart:async';

import 'models/source.dart';
import 'models/video_title.dart';
import 'storage/settings_store.dart';

/// How far a film or an episode was watched.
class Watched {
  const Watched(
    this.key,
    this.titleKey,
    this.at,
    this.length,
    this.when, [
    this.name = '',
    this.marked = false,
  ]);

  factory Watched.fromJson(String key, Map<String, Object?> json) => Watched(
        key,
        json['title']! as String,
        Duration(seconds: json['at']! as int),
        Duration(seconds: json['length']! as int),
        DateTime.fromMillisecondsSinceEpoch(json['when']! as int),
        json['name'] as String? ?? '',
        json['marked'] == true,
      );

  final String key;

  /// The series, for an episode; the same as [key] for a film.
  final String titleKey;
  final Duration at;
  final Duration length;
  final DateTime when;

  /// For the page of the account, which does not know the titles.
  final String name;

  /// Said to be seen by the person, not watched here.
  final bool marked;

  Map<String, Object?> toJson() => {
        'title': titleKey,
        'at': at.inSeconds,
        'length': length.inSeconds,
        'when': when.millisecondsSinceEpoch,
        'name': name,
        if (marked) 'marked': true,
      };

  double get progress => length == Duration.zero
      ? 0
      : (at.inSeconds / length.inSeconds).clamp(0, 1);

  /// The end credits do not count.
  bool get finished => progress > 0.94;
}

/// The list of the person and where each video was left. Keys and times only.
class Watching {
  Watching(this._store);

  static const _pause = Duration(seconds: 15);

  /// In older files, a recording had its position too: left out.
  static const _recordings = 'enregistrement/';

  static const _later = Duration(seconds: 5);

  /// A glance is not a start.
  static const _least = Duration(seconds: 20);

  final SettingsStore _store;

  /// Told each time something is written.
  void Function()? onSaved;

  /// Told instead when a video that plays moved on.
  void Function()? onMoved;
  final _watched = <String, Watched>{};
  final list = <String>{};
  DateTime _savedAt = DateTime(0);
  Future<void>? _started;

  Future<void> start() => _started ??= _load();

  Future<void> _load() async {
    final json = await _store.loadWatching();
    list.addAll((json['list'] as List? ?? []).cast<String>());
    for (final item in json['watched'] as List? ?? []) {
      if (item
          case [
            final String key,
            final String titleKey,
            final int at,
            final int length,
            final int time,
            ...final more,
          ] when !key.startsWith(_recordings)) {
        _watched[key] = Watched(
          key,
          titleKey,
          Duration(seconds: at),
          Duration(seconds: length),
          DateTime.fromMillisecondsSinceEpoch(time),
          more.firstOrNull as String? ?? '',
          more.elementAtOrNull(1) == true,
        );
      }
    }
  }

  Watched? of(String key) => _watched[key];

  /// The last video watched of a title, or for want of one the last marked.
  Watched? lastOf(String titleKey) => _watched.values
      .where((w) => w.titleKey == titleKey)
      .fold<Watched?>(
        null,
        (last, w) => last == null ||
                (w.marked == last.marked
                    ? w.when.isAfter(last.when)
                    : last.marked)
            ? w
            : last,
      );

  /// Titles to go on with, the latest first. A finished film leaves the list. A
  /// series whose episodes were only marked is in it: the next one waits.
  Iterable<String> get started {
    final latest = _watched.values.toList()
      ..sort((a, b) => b.when.compareTo(a.when));
    return {
      for (final w in latest)
        if (w.key != w.titleKey || !w.finished) w.titleKey,
    };
  }

  /// Seen elsewhere, or before Alpha. What was watched here, even in part,
  /// stays in the history, on its day.
  void mark(Iterable<Feature> videos) {
    var when = DateTime.now();
    for (final video in videos) {
      final before = _watched[video.key];
      if (before?.finished ?? false) continue;
      if (before != null) {
        _watched[video.key] = Watched(
          video.key,
          before.titleKey,
          before.length,
          before.length,
          // Later than what the account has, or it would come back.
          before.when.add(_later),
          before.name,
          before.marked,
        );
        continue;
      }
      final length = switch (video.episode?.length) {
        final known? when known > Duration.zero => known,
        _ => const Duration(minutes: 1),
      };
      _watched[video.key] = Watched(
        video.key, video.title.key, length, length, when, video.fullName, true,
      );
      // In the order of the season: the last one is the latest.
      when = when.add(const Duration(milliseconds: 1));
    }
    save();
  }

  void unmark(Iterable<Feature> videos) {
    for (final video in videos) {
      _watched.remove(video.key);
    }
    save();
  }

  void toggle(String key) {
    if (!list.remove(key)) list.add(key);
    save();
  }

  /// Called every second while a video plays: writes from time to time.
  void keep(Feature feature, Duration at, Duration length) {
    if (at < _least || length == Duration.zero) return;
    final now = DateTime.now();
    _watched[feature.key] =
        Watched(feature.key, feature.title.key, at, length, now, feature.fullName);
    if (now.difference(_savedAt) > _pause) _write(onMoved);
  }

  Iterable<Watched> get all => _watched.values;

  /// Films and episodes watched or marked, the latest first.
  List<Watched> get history =>
      [..._watched.values]..sort((a, b) => b.when.compareTo(a.when));

  /// Takes what was watched elsewhere. A null value is forgotten.
  void adopt(Set<String> titles, Map<String, Watched?> watched) {
    list
      ..clear()
      ..addAll(titles);
    for (final MapEntry(:key, :value) in watched.entries) {
      value == null ? _watched.remove(key) : _watched[key] = value;
    }
    save();
  }

  void moveSource(String from, String to) {
    String key(String old) => movedKey(old, from, to);
    final titles = [...list.map(key)];
    list
      ..clear()
      ..addAll(titles);
    final watched = [..._watched.values];
    _watched.clear();
    for (final w in watched) {
      _watched[key(w.key)] = Watched(
        key(w.key), key(w.titleKey), w.at, w.length, w.when, w.name,
        w.marked,
      );
    }
    save();
  }

  /// These videos alone.
  void forgetAll(Iterable<String> keys) {
    keys.toList().forEach(_watched.remove);
    save();
  }

  /// Of a video, or of all those of a title but the marked ones.
  void forget(String key) {
    _watched.removeWhere(
      (_, w) => w.key == key || (w.titleKey == key && !w.marked),
    );
    save();
  }

  void save() => _write(onSaved);

  void _write(void Function()? tell) {
    _savedAt = DateTime.now();
    tell?.call();
    unawaited(_store.saveWatching({
      'list': list.toList(),
      'watched': [
        for (final w in _watched.values)
          [
            w.key,
            w.titleKey,
            w.at.inSeconds,
            w.length.inSeconds,
            w.when.millisecondsSinceEpoch,
            w.name,
            if (w.marked) true,
          ],
      ],
    }));
  }
}
