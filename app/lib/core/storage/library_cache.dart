import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models/catchup.dart';
import '../models/channel.dart';
import '../sources/source_loader.dart';
import 'secret_box.dart';

typedef SavedSources = ({DateTime time, Map<String, LoadedSource> sources});

/// The last channels loaded, so that the next start does not wait for the
/// network. Encrypted: the address of a stream holds the password.
class LibraryCache {
  LibraryCache(Directory folder, this._box)
      : _folder = Directory(p.join(folder.path, 'cache'));

  final Directory _folder;
  final SecretBox _box;
  Future<void> _pending = Future.value();

  File get _channels => File(p.join(_folder.path, 'chaines.dat'));

  File guide(String sourceId, int index) =>
      File(p.join(_folder.path, 'guide-$sourceId-$index.gz'));

  Future<void> get settled => _pending;

  Future<SavedSources?> load() async {
    try {
      return await _unpack(_box.open(await _channels.readAsBytes()));
    } on Object {
      return null;
    }
  }

  /// [time] is when the oldest of them was asked.
  void save(Map<String, LoadedSource> sources, DateTime time) {
    _pending = _pending.then((_) async {
      final bytes = _box.seal(await _pack(time, {...sources}));
      await _folder.create(recursive: true);
      final draft = File('${_channels.path}.tmp');
      await draft.writeAsBytes(bytes, flush: true);
      await draft.rename(_channels.path);
    }).catchError((_) {});
  }

  static Future<SavedSources> _unpack(Uint8List bytes) =>
      Isolate.run(() => _decode(bytes));

  static Future<Uint8List> _pack(
    DateTime time,
    Map<String, LoadedSource> sources,
  ) =>
      Isolate.run(() => _encode(time, sources));
}

Uint8List _encode(DateTime time, Map<String, LoadedSource> sources) =>
    Uint8List.fromList(gzip.encode(utf8.encode(jsonEncode({
      'time': time.millisecondsSinceEpoch,
      'sources': {
        for (final MapEntry(:key, :value) in sources.entries)
          key: {
            'guides': [for (final url in value.guideUrls) '$url'],
            'channels': [for (final c in value.channels) _toJson(c)],
          },
      },
    }))));

SavedSources _decode(Uint8List bytes) {
  final json = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map;
  return (
    time: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
    sources: {
      for (final MapEntry(:key, :value) in (json['sources'] as Map).entries)
        key as String: LoadedSource(
          guideUrls: [
            for (final url in (value as Map)['guides'] as List)
              Uri.parse(url as String),
          ],
          channels: [
            for (final item in value['channels'] as List) _fromJson(item as Map),
          ],
        ),
    },
  );
}

Map<String, Object?> _toJson(Channel c) => {
      'id': c.id,
      'name': c.name,
      'url': '${c.streamUrl}',
      'group': c.group,
      'logo': c.logoUrl?.toString(),
      'guide': c.guideId,
      'number': c.number,
      if (c.headers.isNotEmpty) 'headers': c.headers,
      if (c.catchup case final catchup?)
        'catchup': [
          catchup.mode.name,
          catchup.days,
          catchup.template,
          catchup.serverOffset.inMinutes,
        ],
    };

Channel _fromJson(Map<Object?, Object?> json) => Channel(
      id: json['id']! as String,
      name: json['name']! as String,
      streamUrl: Uri.parse(json['url']! as String),
      group: json['group']! as String,
      logoUrl: Uri.tryParse(json['logo'] as String? ?? ''),
      guideId: json['guide'] as String?,
      number: json['number'] as int?,
      headers: (json['headers'] as Map? ?? const {}).cast<String, String>(),
      catchup: switch (json['catchup']) {
        [String mode, int days, String template, int minutes] => Catchup(
            mode: CatchupMode.values.byName(mode),
            days: days,
            template: template,
            serverOffset: Duration(minutes: minutes),
          ),
        _ => null,
      },
    );
