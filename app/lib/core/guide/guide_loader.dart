import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../models/programme.dart';
import '../network/chosen_dns.dart';
import '../network/resolver.dart';
import '../sources/source_exception.dart';
import '../sources/xmltv_parser.dart';
import 'guide_file.dart';
import 'known_guide.dart';

/// Downloads and reads a guide away from the interface thread. Only the
/// channels in [archive] are kept: lower case identifier, days of replay.
/// The result is also written to [file], for the next start, with what the file
/// knew of the channels this guide leaves out.
Future<List<Programme>> loadGuide(
  Uri url,
  Map<String, int> archive,
  File file,
) {
  final dns = resolver.choice;
  return Isolate.run(() async {
    useDns(dns);
    final wanted = _wanted(archive);
    final programmes = withKnown(
      await _load(url, wanted),
      [...?readGuideHere(file)?.where(wanted)],
    );
    try {
      writeGuide(file, programmes);
    } on FileSystemException {
      // A full disk must not hide the guide.
    }
    return programmes;
  });
}

/// Longer guides would fill the memory with thousands of channels.
const guideDaysAhead = 3;
const guideDaysBack = 7;

bool Function(Programme) _wanted(Map<String, int> archive) {
  final now = DateTime.now().toUtc();
  return (p) {
    final days = archive[p.guideId.toLowerCase()];
    if (days == null) return false;
    final kept = days == 0 ? const Duration(hours: 3) : Duration(days: days);
    return p.stop.isAfter(now.subtract(kept));
  };
}

Future<List<Programme>> _load(
  Uri url,
  bool Function(Programme) wanted,
) async {
  final client = http.Client();
  final now = DateTime.now().toUtc();
  try {
    final response = await client
        .send(http.Request('GET', url))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw SourceException(
        SourceFailure.refused,
        statusCode: response.statusCode,
      );
    }
    return await parseXmltv(
      unpack(response.stream.timeout(const Duration(seconds: 60))),
      from: now.subtract(const Duration(days: guideDaysBack)),
      to: now.add(const Duration(days: guideDaysAhead)),
    ).where(wanted).toList();
  } on SourceException {
    rethrow;
  } on Exception {
    // The original error may print the URL, and with it the password.
    throw const SourceException(SourceFailure.unreachable);
  } finally {
    client.close();
  }
}

/// Guides are often gzip files, whatever their name or headers say.
Stream<List<int>> unpack(Stream<List<int>> bytes) async* {
  final chunks = StreamIterator(bytes);
  final head = <int>[];
  while (head.length < 2 && await chunks.moveNext()) {
    head.addAll(chunks.current);
  }
  Stream<List<int>> all() async* {
    yield head;
    while (await chunks.moveNext()) {
      yield chunks.current;
    }
  }

  final packed = head.length >= 2 && head[0] == 0x1f && head[1] == 0x8b;
  yield* packed ? all().transform(gzip.decoder) : all();
}
