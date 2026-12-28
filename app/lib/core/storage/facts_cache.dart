import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models/title_facts.dart';
import '../models/video_title.dart';
import 'secret_box.dart';

typedef SavedFacts = ({DateTime time, TitleFacts facts});

/// What TMDB said of the titles that were looked at. Sealed: it tells what the
/// person is interested in.
class FactsCache {
  FactsCache(Directory folder, this._box)
      : _folder = Directory(p.join(folder.path, 'cache', 'tmdb'));

  /// Nobody looked at it since: it may leave.
  static const _forgotten = Duration(days: 90);

  final Directory _folder;
  final SecretBox _box;
  Future<void> _pending = Future.value();

  Future<void> get settled => _pending;

  File _file(TitleKind kind, int id) =>
      File(p.join(_folder.path, '${kind.name}-$id.dat'));

  Future<SavedFacts?> load(TitleKind kind, int id) async {
    try {
      final clear = _box.open(await _file(kind, id).readAsBytes());
      final json = jsonDecode(utf8.decode(gzip.decode(clear))) as Map;
      return (
        time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
        facts: TitleFacts.fromJson(json['facts'] as Map),
      );
    } on Object {
      return null;
    }
  }

  /// Aside then renamed: never half a file.
  void save(TitleKind kind, int id, SavedFacts value) {
    _pending = _pending.then((_) async {
      final sealed = _box.seal(Uint8List.fromList(gzip.encode(utf8.encode(
        jsonEncode({
          'time': value.time.millisecondsSinceEpoch,
          'facts': value.facts.toJson(),
        }),
      ))));
      await _folder.create(recursive: true);
      final file = _file(kind, id);
      final draft = File('${file.path}.tmp');
      await draft.writeAsBytes(sealed, flush: true);
      await draft.rename(file.path);
    }).catchError((_) {});
  }

  void tidy() {
    _pending = _pending.then((_) async {
      if (!await _folder.exists()) return;
      final limit = DateTime.now().subtract(_forgotten);
      await for (final entry in _folder.list()) {
        if (entry is! File) continue;
        if ((await entry.lastModified()).isBefore(limit)) await entry.delete();
      }
    }).catchError((_) {});
  }
}
