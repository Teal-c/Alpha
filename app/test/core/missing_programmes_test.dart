import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/guide/guide.dart';
import 'package:alpha/core/guide/missing_programmes.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/library_channel.dart';
import 'package:alpha/core/models/programme.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/xtream_programmes.dart';

import 'catalogue_test.dart' show source;

LibraryChannel channel(int id) => LibraryChannel(
      's1',
      Channel(
        id: 'xtream:$id',
        name: 'Chaîne $id',
        streamUrl: Uri.parse('http://example.test/$id'),
        guideId: 'c$id',
      ),
    );

void main() {
  final now = DateTime.now().toUtc();
  Programme programme(int id, int hours, [String title = 'Trouvé']) =>
      Programme(
        guideId: 'c$id',
        title: title,
        start: now.add(Duration(hours: hours)),
        stop: now.add(Duration(hours: hours + 1)),
      );

  Future<void> wait(int milliseconds) =>
      Future.delayed(Duration(milliseconds: milliseconds));

  test('asks one at a time, the last one seen first, and once', () async {
    final asked = <String>[];
    final guide = Guide();
    late final MissingProgrammes subject;
    subject = MissingProgrammes(
      (_, item) async {
        asked.add(item.channel.id);
        return item.channel.id.endsWith('2') ? [] : [programme(1, 0)];
      },
      sourceOf: (_) => source,
      onFound: (_) => subject.fill(guide, (_) => Duration.zero),
    );
    addTearDown(subject.close);
    final [one, two] = [channel(1), channel(2)];
    subject
      ..want(one)
      ..want(two)
      ..want(two);
    await wait(1100);
    expect(asked, ['xtream:2', 'xtream:1']);
    expect(guide.of(one).single.title, 'Trouvé');
    expect(guide.lacks(two, now), isTrue);
    subject
      ..want(one)
      ..want(two);
    await wait(600);
    expect(asked, hasLength(2));

    // The guide was read again, still without this channel.
    final next = Guide();
    subject.fill(next, (_) => Duration.zero);
    expect(next.of(one), hasLength(1));
  });

  test('leaves alone a source that does not answer', () async {
    var asked = 0;
    final subject = MissingProgrammes(
      (_, _) async {
        asked++;
        throw const SourceException(SourceFailure.unreachable);
      },
      sourceOf: (_) => source,
      onFound: (_) => fail('nothing was found'),
    );
    addTearDown(subject.close);
    for (var i = 0; i < 5; i++) {
      subject.want(channel(i));
    }
    await wait(1500);
    expect(asked, 1);
  });

  test('adds to what is known of the past, never over the guide', () {
    final guide = Guide()
      ..add('s1', [programme(1, -5, 'Hier'), programme(2, 0, 'Guide')],
          Duration.zero)
      ..fill(channel(1), [programme(1, 0)], Duration.zero)
      ..fill(channel(2), [programme(2, 0)], Duration.zero);
    expect([for (final p in guide.of(channel(1))) p.title], ['Hier', 'Trouvé']);
    expect(guide.of(channel(2)).single.title, 'Guide');
  });

  test('reads the texts in base 64 or not, and leaves what has no time', () {
    final start = now.millisecondsSinceEpoch ~/ 1000;
    Map<String, Object?> item(String title, Object? from) => {
          'title': title,
          'description': '',
          'start_timestamp': from,
          'stop_timestamp': '${start + 3600}',
        };
    final found = parseProgrammes({
      'epg_listings': [
        item(base64.encode(utf8.encode('Été à la mer')), '$start'),
        item('Journal : 20 h', start),
        item('Sans heure', null),
      ],
    }, 'c1');
    expect([for (final p in found) p.title], ['Été à la mer', 'Journal : 20 h']);
    expect(found.first.start.isUtc, isTrue);
    expect(parseProgrammes([], 'c1'), isEmpty);
  });
}
