import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../catalogue.dart';
import '../library.dart';
import '../models/channel.dart';
import '../models/source.dart';
import '../sources/source_exception.dart';

/// The names of the groups of each source, for the page of the account where
/// they are shown or hidden: only the applications can ask the sources.
///
/// Two devices may know different lists. One is sent when it was just learned,
/// never because another device sent its own: they would go on for ever.
class GroupLists {
  GroupLists(this._library, this._catalogue) {
    _library.addListener(_follow);
  }

  /// The picture comes first, then the questions about the groups.
  static const _delay = Duration(seconds: 15);
  static const _retry = Duration(minutes: 10);

  /// A sealed entry holds 18 kB.
  static const _partBytes = 12000;

  final Library _library;
  final Catalogue _catalogue;

  /// By source, kind and place: "s1/film/0".
  final _parts = <String, List<String>>{};
  final _seen = <String, List<Channel>>{};
  final _learned = <Source>{};
  Timer? _soon;
  bool _closed = false;

  /// Something new is to be sent.
  void Function()? onChanged;

  /// True when the account already has a list that starts with this.
  bool Function(String prefix)? isShared;

  Map<String, List<String>> get parts => {
        for (final MapEntry(:key, :value) in _parts.entries)
          if (_hasSource(key)) key: value,
      };

  /// A list not learned here says nothing: the one of the account stays.
  bool isUnsure(String key) {
    final prefix = key.substring(0, key.lastIndexOf('/') + 1);
    return _hasSource(key) && !_parts.keys.any((k) => k.startsWith(prefix));
  }

  bool _hasSource(String key) =>
      _library.sources.any((s) => key.startsWith('${s.id}/'));

  void adopt(String key, Object? value) => value == null
      ? _parts.remove(key)
      : _parts[key] = (value as List).cast<String>();

  Iterable<Source> get _unknown => _library.sources.where(
        (s) => s.kind == SourceKind.xtream && !_learned.contains(s),
      );

  void _learnIn(Duration delay) {
    if (_unknown.isEmpty || (_soon?.isActive ?? false)) return;
    _soon = Timer(delay, () => unawaited(_learn()));
  }

  /// Asks the sources for the names of their groups of films and of series.
  Future<void> _learn() async {
    var missing = false;
    for (final source in _unknown.toList()) {
      try {
        for (final kind in TitleKind.values) {
          final names = await _catalogue.groupNames(source, kind);
          _put('${source.id}/${kind.name}/', names);
        }
        _learned.add(source);
      } on SourceException {
        missing = true;
      }
    }
    if (!_closed) _learnIn(missing ? _retry : _delay);
  }

  void _follow() {
    _learnIn(_delay);
    for (final source in _library.sources) {
      final channels = _library.channelsOf(source.id);
      final before = _seen[source.id];
      // A file of this device means nothing elsewhere.
      if (channels == null ||
          identical(channels, before) ||
          source.kind == SourceKind.m3uFile) {
        continue;
      }
      _seen[source.id] = channels;
      final names = _namesOf(channels);
      final prefix = '${source.id}/${HiddenGroups.live}/';
      // Read from the files of this device, it may be older than the other.
      final fresh = before == null
          ? !(isShared?.call(prefix) ?? false)
          : !listEquals(names, _namesOf(before));
      if (fresh) _put(prefix, names);
    }
  }

  static List<String> _namesOf(List<Channel> channels) =>
      [...{for (final c in channels) c.group}..remove('')];

  void _put(String prefix, List<String> names) {
    if (names.isEmpty) return;
    _parts.removeWhere((key, _) => key.startsWith(prefix));
    var part = <String>[], bytes = 0, place = 0;
    for (final name in names) {
      final size = utf8.encode(jsonEncode(name)).length + 1;
      if (bytes + size > _partBytes && part.isNotEmpty) {
        _parts['$prefix${place++}'] = part;
        (part, bytes) = ([], 0);
      }
      part.add(name);
      bytes += size;
    }
    _parts['$prefix$place'] = part;
    onChanged?.call();
  }

  void dispose() {
    _closed = true;
    _soon?.cancel();
    _library.removeListener(_follow);
  }
}
