import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/guide/guide.dart';
import 'package:alpha/core/guide/guide_file.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/library_channel.dart';
import 'package:alpha/core/models/programme.dart';

final start = DateTime.utc(2026, 12, 26, 20);

LibraryChannel on(String source) => LibraryChannel(
      source,
      Channel(
        id: 'a',
        name: 'A',
        guideId: 'One.fr',
        streamUrl: Uri.parse('http://example.test/a'),
      ),
    );

Programme programme(String title) => Programme(
      guideId: 'one.FR',
      title: title,
      start: start,
      stop: start.add(const Duration(hours: 1)),
      description: 'Texte',
    );

void main() {
  test('keeps the guides of two sources apart, with their offset', () {
    final guide = Guide()
      ..add('s1', [programme('Un')], Duration.zero)
      ..add('s2', [programme('Deux')], const Duration(hours: 2));
    expect(guide.onAir(on('s1'), start)?.title, 'Un');
    expect(guide.onAir(on('s2'), start), isNull);
    expect(
      guide.onAir(on('s2'), start.add(const Duration(hours: 2)))?.title,
      'Deux',
    );
    // A source without a guide borrows the one of another.
    expect(guide.onAir(on('s3'), start)?.title, 'Un');
  });

  group('one programme at a time', () {
    Programme at(String title, int from, int to, [String? description]) =>
        Programme(
          guideId: 'one.fr',
          title: title,
          start: start.add(Duration(minutes: from)),
          stop: start.add(Duration(minutes: to)),
          description: description,
        );
    List<(String, int, int)> read(List<Programme> programmes) {
      final guide = Guide()..add('s1', programmes, Duration.zero);
      return [
        for (final p in guide.of(on('s1')))
          (
            p.title,
            p.start.difference(start).inMinutes,
            p.stop.difference(start).inMinutes,
          ),
      ];
    }

    test('announced twice, with a small difference', () {
      expect(
        read([at('A', 0, 60), at('A', 1, 59), at('B', 60, 90), at('B.', 59, 90)]),
        [('A', 0, 59), ('B.', 59, 90)],
      );
      // The one that tells something is kept.
      expect(
        Guide()
          ..add('s1', [at('A', 0, 60), at('A', 1, 60, 'Texte')], Duration.zero),
        isA<Guide>().having(
          (g) => g.of(on('s1')).single.description,
          'description',
          'Texte',
        ),
      );
    });

    test('a programme that begins ends the one before', () {
      expect(read([at('A', 0, 70), at('B', 60, 90)]), [
        ('A', 0, 60),
        ('B', 60, 90),
      ]);
      expect(read([at('Court', 0, 5), at('Long', 2, 60)]), [
        ('Court', 0, 2),
        ('Long', 2, 60),
      ]);
      expect(read([at('Court', 0, 5), at('Long', 0, 60)]), [('Long', 0, 60)]);
    });

    test('a hole stays a hole, and neighbours are left alone', () {
      final programmes = [at('A', 0, 30), at('B', 30, 60), at('C', 90, 120)];
      expect(read(programmes), [('A', 0, 30), ('B', 30, 60), ('C', 90, 120)]);
    });

    test('two guides of one source are read as one', () {
      final guide = Guide()
        ..add('s1', [at('A', 0, 60)], Duration.zero)
        ..add('s1', [at('A', 0, 60), at('B', 60, 90)], Duration.zero);
      expect(guide.of(on('s1')).map((p) => p.title), ['A', 'B']);
      // The same list for a source without a guide.
      expect(guide.of(on('s2')).map((p) => p.title), ['A', 'B']);
    });
  });

  test('writes and reads back a guide', () async {
    final folder = Directory.systemTemp.createTempSync('alpha');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = File('${folder.path}/cache/guide.gz');
    expect(await readGuide(file), isNull);
    writeGuide(file, [programme('Été')]);
    final read = (await readGuide(file))!.single;
    expect((read.title, read.start, read.description), ('Été', start, 'Texte'));
  });
}
