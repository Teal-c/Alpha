import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:path/path.dart' as p;

/// Logos, posters and stills, kept on the device: they come from the network
/// once. The oldest ones leave when there are too many. The names of the files
/// say nothing of the addresses.
class PictureStore {
  PictureStore({this.most = 250 << 20});

  /// Bytes on the disk.
  final int most;

  /// A picture may change under the same address.
  static const _age = Duration(days: 60);
  static const _wait = Duration(seconds: 30);
  static const _sha = DartSha256();

  Directory? _folder;
  Timer? _tidying;
  final _client = HttpClient()
    ..autoUncompress = false
    ..maxConnectionsPerHost = 8
    ..connectionTimeout = _wait;
  final _asked = <String, Future<Uint8List>>{};

  /// Without it, nothing is kept: every picture comes from the network.
  void openIn(Directory data) {
    if (_folder != null) return;
    _folder = Directory(p.join(data.path, 'cache', 'images'));
    // Not while the first page comes.
    _tidying = Timer(const Duration(minutes: 1), () => unawaited(tidy()));
  }

  File? _file(String url) {
    final folder = _folder;
    if (folder == null) return null;
    final name = [
      for (final byte in _sha.hashSync(utf8.encode(url)).bytes.take(20))
        byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    // No folder with tens of thousands of files.
    return File(p.join(folder.path, name.substring(0, 2), name));
  }

  /// The same picture in two places is asked for once.
  Future<Uint8List> bytes(String url) {
    if (_asked[url] case final running?) return running;
    final asked = _asked[url] = _bytes(url);
    asked.whenComplete(() => _asked.remove(url)).ignore();
    return asked;
  }

  Future<Uint8List> _bytes(String url) async {
    final file = _file(url);
    final old = file == null ? null : await _read(file);
    if (old != null && !old.isOld) return old.bytes;
    try {
      final fresh = await _download(url);
      if (file != null) unawaited(_keep(file, fresh));
      return fresh;
    } on Object {
      // Better the old one than none.
      if (old != null) return old.bytes;
      rethrow;
    }
  }

  static Future<({Uint8List bytes, bool isOld})?> _read(File file) async {
    try {
      final time = await file.lastModified();
      return (
        bytes: await file.readAsBytes(),
        isOld: DateTime.now().difference(time) > _age,
      );
    } on FileSystemException {
      return null;
    }
  }

  Future<Uint8List> _download(String url) async {
    final request = await _client.getUrl(Uri.parse(url));
    final response = await request.close().timeout(_wait);
    if (response.statusCode != HttpStatus.ok) {
      unawaited(response.drain<void>().catchError((_) {}));
      throw HttpException('${response.statusCode}');
    }
    final all = BytesBuilder(copy: false);
    await for (final part in response.timeout(_wait)) {
      all.add(part);
    }
    if (all.isEmpty) throw const HttpException('empty');
    return all.takeBytes();
  }

  static Future<void> _keep(File file, Uint8List bytes) async {
    try {
      await file.parent.create(recursive: true);
      final draft = File('${file.path}.tmp');
      await draft.writeAsBytes(bytes);
      await draft.rename(file.path);
    } on FileSystemException {
      // A full disk must not hide the pictures.
    }
  }

  /// It was not a picture: some servers answer a page.
  Future<void> forget(String url) async {
    try {
      await _file(url)?.delete();
    } on FileSystemException {
      // Never kept.
    }
  }

  /// Takes the oldest ones away, down to four fifths of [most].
  Future<void> tidy() async {
    final folder = _folder;
    if (folder == null) return;
    try {
      await _tidy(folder.path, most);
    } on FileSystemException {
      // Another time.
    }
  }

  static Future<void> _tidy(String folder, int most) => Isolate.run(() {
        final root = Directory(folder);
        if (!root.existsSync()) return;
        final files = [
          for (final entry in root.listSync(recursive: true))
            if (entry is File) (file: entry, stat: entry.statSync()),
        ];
        var size = files.fold(0, (sum, f) => sum + f.stat.size);
        if (size <= most) return;
        files.sort((a, b) => a.stat.modified.compareTo(b.stat.modified));
        for (final (:file, :stat) in files) {
          if (size <= most * 4 ~/ 5) return;
          file.deleteSync();
          size -= stat.size;
        }
      });

  void close() {
    _tidying?.cancel();
    _folder = null;
  }
}
