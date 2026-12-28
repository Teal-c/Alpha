import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import '../models/programme.dart';

/// The last guide downloaded, so that the next start shows it at once.
void writeGuide(File file, List<Programme> programmes) {
  file.parent.createSync(recursive: true);
  final draft = File('${file.path}.tmp')
    ..writeAsBytesSync(GZipCodec(level: 1).encode(utf8.encode(jsonEncode([
      for (final p in programmes)
        [
          p.guideId,
          p.title,
          p.start.millisecondsSinceEpoch,
          p.stop.millisecondsSinceEpoch,
          p.description,
        ],
    ]))));
  draft.renameSync(file.path);
}

/// Null when there is no usable file. Reads away from the interface thread.
Future<List<Programme>?> readGuide(File file) =>
    Isolate.run(() => readGuideHere(file));

/// The same, for who is already away from the interface thread.
List<Programme>? readGuideHere(File file) {
  DateTime time(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value! as int, isUtc: true);
  try {
    final json = jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync())));
    return [
      for (final [guideId, title, start, stop, description] in json as List)
        Programme(
          guideId: guideId as String,
          title: title as String,
          start: time(start),
          stop: time(stop),
          description: description as String?,
        ),
    ];
  } on Object {
    return null;
  }
}
