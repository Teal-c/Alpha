import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/guide/guide_file.dart';
import 'package:alpha/core/guide/guide_loader.dart';
import 'package:alpha/core/models/programme.dart';

void main() {
  final now = DateTime.now().toUtc();
  final hour = DateTime.utc(now.year, now.month, now.day, now.hour);
  Programme at(String id, int from, String title) => Programme(
        guideId: id,
        title: title,
        start: hour.add(Duration(hours: from)),
        stop: hour.add(Duration(hours: from + 1)),
      );
  String xml(Programme p) {
    String time(DateTime t) =>
        '${t.toIso8601String().replaceAll(RegExp('[-:T]'), '').substring(0, 14)}'
        ' +0000';
    return '<programme start="${time(p.start)}" stop="${time(p.stop)}" '
        'channel="${p.guideId}"><title>${p.title}</title></programme>';
  }

  test('a channel left out of the new guide keeps what was known', () async {
    final folder = await Directory.systemTemp.createTemp('guide');
    addTearDown(() => folder.delete(recursive: true));
    final file = File('${folder.path}/guide.gz');
    writeGuide(file, [
      at('a.fr', -2, 'A avant'),
      at('a.fr', 0, 'A ancien'),
      at('B.fr', 0, 'B connu'),
      at('b.fr', -60, 'B trop vieux'),
      at('parti.fr', 0, 'Plus dans la source'),
    ]);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) {
      request.response
        ..write('<tv>${xml(at('a.fr', 0, 'A nouveau'))}</tv>')
        ..close();
    });
    final guide = await loadGuide(
      Uri.parse('http://127.0.0.1:${server.port}/'),
      {'a.fr': 2, 'b.fr': 2},
      file,
    );
    expect(guide.map((p) => p.title), ['A nouveau', 'A avant', 'B connu']);
    // Written too, for the next start and the next hole.
    final kept = await readGuide(file);
    expect(kept!.map((p) => p.title), ['A nouveau', 'A avant', 'B connu']);
  });
}
