import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models/source.dart';
import '../models/video_title.dart';
import 'secret_box.dart';
import 'title_json.dart';

/// What the sources said of films or of series, and when. [sources] tells
/// where each one was: another address has other titles.
typedef SavedTitles = ({
  DateTime time,
  Map<String, String> sources,
  List<VideoTitle> titles,
});

typedef SavedSheet = ({DateTime time, TitleDetails details});

/// The whole catalogue and the pages already opened, so that neither waits for
/// the network. Sealed: some servers put their address in that of the posters.
/// Read and sealed away from the interface: there may be 50 000 titles.
class TitleCache {
  TitleCache(Directory folder, this._box)
      : _folder = Directory(p.join(folder.path, 'cache')),
        _sheets = Directory(p.join(folder.path, 'cache', 'fiches'));

  /// Of the kept catalogue. One written before is shown, then asked again.
  static const _form = 3;

  final Directory _folder;
  final Directory _sheets;
  final SecretBox _box;
  Future<void> _pending = Future.value();

  static String placeOf(Source source) =>
      '${source.location}|${source.username}';

  File _file(TitleKind kind) => File(p.join(_folder.path, 'titres-${kind.name}.dat'));

  /// The key in hexadecimal: Windows does not tell capitals from small letters.
  File? _sheet(String key) {
    final name = [
      for (final byte in utf8.encode(key)) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return name.length > 200 ? null : File(p.join(_sheets.path, '$name.dat'));
  }

  Future<void> get settled => _pending;

  Future<SavedTitles?> load(TitleKind kind) async {
    try {
      return await _readTitles(_file(kind).path, _box, kind);
    } on Object {
      return null;
    }
  }

  void save(TitleKind kind, SavedTitles value) =>
      _later(_file(kind), () => _packTitles(value, _box));

  Future<SavedSheet?> loadSheet(String key) async {
    try {
      final json = jsonDecode(
        utf8.decode(gzip.decode(_box.open(await _sheet(key)!.readAsBytes()))),
      ) as Map;
      return (
        time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
        details: detailsFromJson(json['details'] as Map),
      );
    } on Object {
      return null;
    }
  }

  void saveSheet(String key, SavedSheet value) {
    final file = _sheet(key);
    if (file == null) return;
    _later(
      file,
      () async => _box.seal(Uint8List.fromList(gzip.encode(utf8.encode(
        jsonEncode({
          'time': value.time.millisecondsSinceEpoch,
          'details': detailsToJson(value.details),
        }),
      )))),
    );
  }

  /// Forgets the pages of the titles of [kind] that no source has any more.
  /// [keys] are all those there are, from [sources].
  void keepOnly(TitleKind kind, Set<String> keys, Set<String> sources) {
    _pending = _pending
        .then((_) => _dropOthers(_sheets.path, kind, keys, sources))
        .catchError((_) {});
  }

  /// One after the other, aside then renamed: never half a file.
  void _later(File file, Future<Uint8List> Function() bytes) {
    _pending = _pending.then((_) async {
      final sealed = await bytes();
      await file.parent.create(recursive: true);
      final draft = File('${file.path}.tmp');
      await draft.writeAsBytes(sealed, flush: true);
      await draft.rename(file.path);
    }).catchError((_) {});
  }

  static Future<void> _dropOthers(
    String path,
    TitleKind kind,
    Set<String> keys,
    Set<String> sources,
  ) =>
      Isolate.run(() {
        final folder = Directory(path);
        if (!folder.existsSync()) return;
        final gone = <File>[];
        var kept = 0;
        for (final entry in folder.listSync()) {
          if (entry is! File) continue;
          final title = VideoTitle.ofKey(_keyOf(entry) ?? '');
          if (title == null || title.kind != kind) continue;
          if (!sources.contains(title.sourceId)) {
            entry.deleteSync();
          } else if (keys.contains(title.key)) {
            kept++;
          } else {
            gone.add(entry);
          }
        }
        // Some sources forget a part of their list for a day: the pages are
        // not thrown away for that.
        if (gone.length > 50 && gone.length > kept ~/ 10) return;
        for (final file in gone) {
          file.deleteSync();
        }
      });

  static String? _keyOf(File file) {
    final name = p.basenameWithoutExtension(file.path);
    try {
      return utf8.decode([
        for (var i = 0; i < name.length; i += 2)
          int.parse(name.substring(i, i + 2), radix: 16),
      ]);
    } on Object {
      return null;
    }
  }

  static Future<SavedTitles> _readTitles(
    String path,
    SecretBox box,
    TitleKind kind,
  ) =>
      Isolate.run(() {
        final clear = box.open(File(path).readAsBytesSync());
        final json = jsonDecode(utf8.decode(gzip.decode(clear))) as Map;
        return (
          time: DateTime.fromMillisecondsSinceEpoch(
            json['form'] == _form ? json['time'] as int : 0,
          ),
          sources: (json['sources'] as Map).cast<String, String>(),
          titles: [
            for (final item in json['titles'] as List)
              titleFromJson(kind, item as Map),
          ],
        );
      });

  static Future<Uint8List> _packTitles(SavedTitles value, SecretBox box) =>
      Isolate.run(
        () => box.seal(Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode({
          'form': _form,
          'time': value.time.millisecondsSinceEpoch,
          'sources': value.sources,
          'titles': [for (final t in value.titles) titleToJson(t)],
        }))))),
      );
}
