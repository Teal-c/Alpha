import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:alpha/core/catalogue.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/seen_videos.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/sources/xtream_client.dart';
import 'package:alpha/core/storage/settings_store.dart';

import 'catalogue_test.dart' show ClearBox, answers, source;

/// The marks of the person, and what the device keeps of the catalogue.
void main() {
  late Directory folder;
  late SettingsStore store;
  late Library library;
  late Catalogue subject;
  late List<String> asked;
  var down = false;

  Catalogue open() => Catalogue(
        library,
        store,
        clientOf: (source) => XtreamClient(
          XtreamAccount(
            server: source.location,
            username: source.username,
            password: source.password,
          ),
          client: MockClient((request) async {
            final action = request.url.queryParameters['action']!;
            asked.add(action);
            return down
                ? http.Response('', 500)
                : http.Response.bytes(
                    utf8.encode(jsonEncode(answers[action])),
                    200,
                  );
          }),
        ),
      );

  setUp(() async {
    down = false;
    asked = [];
    folder = Directory.systemTemp.createTempSync('alpha');
    store = SettingsStore(folder, ClearBox());
    library = Library(
      store,
      loadSource: (_) async => const LoadedSource(channels: [], guideUrls: []),
      loadGuide: (_, _, _) async => [],
    );
    await library.addSource(source);
    subject = open();
  });

  tearDown(() async {
    await library.settled;
    await subject.settled;
    await store.settled;
    library.dispose();
    subject.dispose();
    folder.deleteSync(recursive: true);
  });

  const length = Duration(minutes: 10);

  Future<(VideoTitle, List<Episode>)> series([Catalogue? of]) async {
    final catalogue = of ?? subject;
    await catalogue.open(TitleKind.series);
    final title = catalogue.visible.single;
    return (title, (await catalogue.details(title)).episodes);
  }

  test('marks a season: goes on with the next one, in the history',
      () async {
    final (title, episodes) = await series();
    subject.setSeen(title, episodes.where((e) => e.season == 1), true);
    expect([for (final e in episodes) subject.isSeen(title, e)],
        [true, true, false]);
    expect(subject.nextEpisode(title, episodes)?.name, 'C');
    expect(subject.watching.history, hasLength(2));
    subject.show((kind: TitleShelfKind.resume, group: null));
    expect(subject.visible, [title]);

    await store.settled;
    final again = open();
    addTearDown(again.dispose);
    await again.watching.start();
    expect(again.isSeen(title, episodes.first), isTrue);
    expect(again.watching.history, hasLength(2));
    await again.settled;

    subject.setSeen(title, episodes, false);
    expect(subject.watching.all, isEmpty);
    expect(subject.nextEpisode(title, episodes)?.name, 'A');
  });

  test('what is being watched wins over what is marked', () async {
    final (title, episodes) = await series();
    subject.watching
        .keep(subject.feature(title, episodes[1])!, length ~/ 2, length);
    subject.setSeen(title, [episodes[0]], true);
    expect(subject.nextEpisode(title, episodes)?.name, 'B');
    // Marked halfway: seen, and still in the history.
    subject.setSeen(title, [episodes[1]], true);
    expect(subject.watching.history.every((w) => w.finished), isTrue);
    expect(subject.nextEpisode(title, episodes)?.name, 'C');
    subject.watching.keep(subject.feature(title, episodes[1])!, length, length);
    // Watched to its end: keeps its day and its place in the history.
    subject.setSeen(title, episodes.take(2), true);
    expect(subject.watching.history, hasLength(2));
    expect(subject.nextEpisode(title, episodes)?.name, 'C');
  });

  test('a series seen to the end leaves what is to go on with', () async {
    final (title, episodes) = await series();
    subject.watching.keep(subject.feature(title, episodes[0])!, length, length);
    subject.show((kind: TitleShelfKind.resume, group: null));
    expect(subject.visible, [title]);
    subject.setSeen(title, episodes, true);
    expect(subject.areSeen(title, episodes), isTrue);
    expect(subject.visible, isEmpty);
    subject.setSeen(title, [episodes.last], false);
    expect(subject.visible, [title]);
  });

  test('a film is marked, and forgetting a position keeps the mark', () async {
    await subject.open(TitleKind.film);
    final film = subject.visible.first;
    subject.setSeen(film, [null], true);
    expect(subject.isSeen(film, null), isTrue);
    subject.setSeen(film, [null], false);
    expect(subject.isSeen(film, null), isFalse);
  });

  test('the next start has the catalogue and the pages without the network',
      () async {
    final (title, episodes) = await series();
    await subject.open(TitleKind.film);
    await subject.settled;
    await store.settled;
    asked.clear();
    down = true;
    final again = open();
    addTearDown(again.dispose);
    final (known, same) = await series(again);
    expect(known.key, title.key);
    expect([for (final e in same) (e.id, e.name, e.picture)],
        [for (final e in episodes) (e.id, e.name, e.picture)]);
    expect(await again.newDetails(known), isNull);
    await again.open(TitleKind.film);
    expect(again.visible, hasLength(2));
    expect(asked, isEmpty);

    // Asked for by the person: the source answers again, or keeps its titles.
    await again.refresh();
    expect(asked, isNotEmpty);
    expect(again.visible, hasLength(2));
    expect(again.failed, isFalse);
    await again.settled;
  });

  test('titles of another address are not taken from the disk', () async {
    await subject.open(TitleKind.film);
    await subject.settled;
    down = true;
    await library.removeSource(source);
    await library.addSource(const Source(
      id: 's1',
      name: 'Autre',
      kind: SourceKind.xtream,
      location: 'http://autre.test',
      username: 'moi',
      password: 'secret',
    ));
    final again = open();
    addTearDown(again.dispose);
    await again.open(TitleKind.film);
    expect(again.visible, isEmpty);
    expect(again.failed, isTrue);
  });

  test('a source that fails says so for a page never opened', () async {
    down = true;
    final title = VideoTitle.ofKey('s1/series:3')!;
    expect(await subject.knownDetails(title), isNull);
    await expectLater(
      subject.newDetails(title),
      throwsA(isA<SourceException>()),
    );
  });

  test('gets the pages of the list ready', () async {
    await subject.watching.start();
    subject.watching.list.add('s1/series:3');
    await subject.prepareSheets();
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    expect(asked, ['get_series_info']);
    down = true;
    expect(
      (await subject.details(VideoTitle.ofKey('s1/series:3')!)).episodes,
      hasLength(3),
    );
  });
}
