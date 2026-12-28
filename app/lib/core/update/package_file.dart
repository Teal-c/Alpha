import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/dart.dart';

/// The SHA-256 of a file, read piece by piece away from the interface.
Future<String> fingerprintOf(File file) {
  final path = file.path;
  return Isolate.run(() async {
    final sink = const DartSha256().newHashSink();
    await for (final piece in File(path).openRead()) {
      sink.add(piece);
    }
    sink.close();
    final hash = await sink.hash();
    return [
      for (final byte in hash.bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
  });
}
