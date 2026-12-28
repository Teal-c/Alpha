import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:alpha/core/catalogue.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/sources/xtream_client.dart';
import 'package:alpha/core/storage/secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';

const source = Source(
  id: 's1',
  name: 'Test',
  kind: SourceKind.xtream,
  location: 'http://example.test',
  username: 'moi',
  password: 'secret',
);

class ClearBox implements SecretBox {
  @override
  open(List<int> sealed) => Uint8List.fromList(sealed);

  @override
  seal(List<int> clear) => Uint8List.fromList(clear);
}

final drama = (source: source.id, name: 'Drame');

final answers = <String, Object>{
  'get_vod_categories': [
    {'category_id': 1, 'category_name': 'Drame'},
  ],
  'get_vod_streams': [
    {
      'stream_id': 7, 'name': 'Été', 'category_id': '1', 'added': '5',
      'rating': null, 'stream_icon': '', 'container_extension': 'mkv',
    },
    {'stream_id': '8', 'name': 'Hiver', 'category_id': '9', 'added': 10},
  ],
  'get_series_categories': <Object>[],
  'get_series': [
    {'series_id': 3, 'name': 'Suite', 'releaseDate': '2021-02-03'},
  ],
  'get_series_info': {
    'info': {'plot': 'Texte', 'backdrop_path': <String>[]},
    'episodes': {
      '2': [
        {'id': '21', 'episode_num': 1, 'season': 2, 'title': 'C'},
      ],
      '1': [
        {
          'id': '12',
          'episode_num': '2',
          'season': 1,
          'title': 'B',
          'info': {'movie_image': '', 'cover_big': 'http://example.test/b.jpg'},
        },
        {
          'id': '11',
          'episode_num': '1',
          'season': 1,
          'title': 'A',
          'info': {'movie_image': 'http://example.test/a.jpg'},
        },
      ],
    },
  },
};

void main() {
  late Directory folder;
  late SettingsStore store;
  late Library library;
  late Catalogue subject;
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
          client: MockClient((request) async => down
              ? http.Response('', 500)
              : http.Response.bytes(
                  utf8.encode(jsonEncode(
                    answers[request.url.queryParameters['action']],
                  )),
                  200,
                )),
        ),
      );

  setUp(() async {
    down = false;
    folder = Directory.systemTemp.createTempSync('alpha');
    store = SettingsStore(folder, ClearBox());
    library = Library(
      store,
      loadSource: (_) async =>
          const LoadedSource(channels: [], guideUrls: []),
      loadGuide: (_, _, _) async => [],
    );
    await library.addSource(source);
    subject = open();
  });

  tearDown(() async {
    await library.settled;
    await store.settled;
    await subject.settled;
    library.dispose();
    subject.dispose();
    folder.deleteSync(recursive: true);
  });

  test('lists the films with their groups', () async {
    await subject.open(TitleKind.film);
    final [summer, winter] = subject.visible;
    expect((summer.name, summer.group, summer.poster), ('Été', 'Drame', null));
    expect(winter.group, '');
    subject.show((kind: TitleShelfKind.latest, group: null));
    expect(subject.visible.first.name, 'Hiver');
    expect(subject.find('ete').single, summer);
    expect(
      '${subject.feature(summer)!.url}',
      'http://example.test/movie/moi/secret/7.mkv',
    );
  });

  test('with ticked groups, only their films exist', () async {
    await library.settled;
    final own = store.of('leo');
    final his = Library(
      own,
      picked: true,
      loadSource: (_) async =>
          const LoadedSource(channels: [], guideUrls: []),
      loadGuide: (_, _, _) async => [],
    );
    await his.start();
    final films = Catalogue(his, own, clientOf: subject.clientOf);
    addTearDown(() async {
      await his.settled;
      await own.settled;
      films.dispose();
      his.dispose();
    });
    await films.open(TitleKind.film);
    expect(films.visible, isEmpty);
    expect(films.groupsOf(TitleKind.film), [drama], reason: 'to choose from');
    films.setHidden(TitleKind.film, [drama], false);
    expect([for (final film in films.visible) film.name], ['Été']);
    // The film without a group cannot be chosen: it stays away.
    films.toggleList(films.visible.single);
    films.watching.toggle('s1/film:8');
    await films.openMine();
    expect([for (final film in films.visible) film.name], ['Été']);
    films.setHidden(TitleKind.film, [drama], true);
    expect(films.visible, isEmpty);
    expect(films.find('ete'), isEmpty);
    expect(films.titleOf('s1/film:7'), isNull);
    // The first profile keeps everything.
    await subject.open(TitleKind.film);
    expect(subject.visible, hasLength(2));
    expect(subject.watching.list, isEmpty);
  });

  List<String> newest(Catalogue from) =>
      [for (final film in from.newest(TitleKind.film)) film.name];

  test('keeps the titles added last for the next start', () async {
    await subject.openNewest();
    expect(newest(subject), ['Hiver', 'Été']);
    expect(subject.newest(TitleKind.series).single.name, 'Suite');
    await store.settled;

    // No question to the source: what was kept is recent enough.
    down = true;
    final again = open();
    addTearDown(again.dispose);
    await again.openNewest();
    expect(newest(again), ['Hiver', 'Été']);
    expect(again.newest(TitleKind.film).last.group, 'Drame');
    expect(again.groupsOf(TitleKind.film), isEmpty);

    // A group hidden since is not shown, and its films are asked for again. The
    // film whose group has no name is not among the chosen ones either.
    down = false;
    library.hide('film', [drama], true, mayHave: (_) => true);
    expect(newest(again), isEmpty);
    await again.openNewest();
    expect(again.groupsOf(TitleKind.film), [drama]);
    expect(newest(again), isEmpty);
    expect(again.newest(TitleKind.series).single.name, 'Suite');
    library.hide('film', [drama], false, mayHave: (_) => true);
    expect(newest(again), ['Hiver', 'Été']);
  });

  test('without its source, a title kept is not shown', () async {
    await subject.openNewest();
    await library.removeSource(source);
    expect(newest(subject), isEmpty);
  });

  test('sorts the episodes and goes on with the next one', () async {
    await subject.open(TitleKind.series);
    final title = subject.visible.single;
    final episodes = (await subject.details(title)).episodes;
    expect([for (final e in episodes) e.name], ['A', 'B', 'C']);
    expect(
      [for (final e in episodes) e.picture?.path],
      ['/a.jpg', '/b.jpg', null],
    );
    final first = subject.feature(title, episodes.first)!;
    expect(subject.after(first)?.episode?.name, 'B');
    expect(subject.after(subject.feature(title, episodes.last)!), isNull);
    final second = subject.beside(first, 1)!;
    expect(subject.beside(second, -1)?.episode?.name, 'A');
    expect(subject.beside(first, -1), isNull);

    const length = Duration(minutes: 10);
    subject.watching.keep(first, const Duration(minutes: 5), length);
    expect(subject.nextEpisode(title, episodes)?.name, 'A');
    subject.watching.keep(first, const Duration(minutes: 10), length);
    expect(subject.nextEpisode(title, episodes)?.name, 'B');
  });

  test('keeps the list and the positions, never an address', () async {
    await subject.open(TitleKind.film);
    final film = subject.visible.first;
    subject
      ..toggleList(film)
      ..watching.keep(
        subject.feature(film)!,
        const Duration(minutes: 5),
        const Duration(minutes: 90),
      )
      ..watching.save();
    await store.settled;
    final text = File('${folder.path}/videotheque.json').readAsStringSync();
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('example.test')));

    final second = open();
    addTearDown(second.dispose);
    await second.open(TitleKind.film);
    second.show((kind: TitleShelfKind.resume, group: null));
    expect(second.visible.single.name, 'Été');
    expect(second.watching.of(film.key)?.at, const Duration(minutes: 5));
    second.show((kind: TitleShelfKind.list, group: null));
    expect(second.visible.single.name, 'Été');
  });

  test('a hidden group leaves the wall and the search, not my list', () async {
    await subject.open(TitleKind.film);
    final film = subject.visible.firstWhere((t) => t.name == 'Été');
    subject
      ..toggleList(film)
      ..setHidden(TitleKind.film, [drama], true);
    expect(subject.groupsOf(TitleKind.film), [drama]);
    expect(subject.chosenCount(TitleKind.film, drama.source), 1);
    expect(subject.shelves.any((s) => s.group == drama), isFalse);
    expect(subject.visible, isEmpty);
    expect(subject.find('été'), isEmpty);
    // Nor the film whose group has no name: it was not chosen.
    expect(subject.find('hiver'), isEmpty);
    subject.show((kind: TitleShelfKind.latest, group: null));
    expect(subject.visible, isEmpty);
    subject.show((kind: TitleShelfKind.list, group: null));
    expect(subject.visible.single.name, 'Été');
    subject.setHidden(TitleKind.film, [drama], false);
    expect(subject.find('été').single.name, 'Été');
    expect(subject.find('hiver').single.name, 'Hiver');
  });

  test('the history keeps finished films, the latest first', () async {
    await subject.open(TitleKind.film);
    final [first, second] = subject.visible;
    const length = Duration(minutes: 90);
    subject.watching.keep(subject.feature(first)!, length, length);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    subject.watching
        .keep(subject.feature(second)!, const Duration(minutes: 9), length);
    expect(
      [for (final w in subject.watching.history) w.name],
      [second.name, first.name],
    );
    expect(subject.watching.started, [second.key]);
    expect(subject.titleOf(first.key), first);
    subject.watching.forget(first.key);
    expect(subject.watching.history.single.key, second.key);
  });

  test('shows the list of the person, films and series together', () async {
    await subject.open(TitleKind.film);
    final film = subject.visible.first;
    await subject.open(TitleKind.series);
    final series = subject.visible.single;
    subject
      ..toggleList(film)
      ..toggleList(series);
    await store.settled;

    final second = open();
    addTearDown(second.dispose);
    await second.openMine();
    expect({for (final t in second.visible) t.name}, {'Été', 'Suite'});
    expect(second.loading, isFalse);
    await second.open(TitleKind.film);
    expect(second.mine, isFalse);
    expect(second.visible, hasLength(2));
    expect(second.shelf, allTitles);
  });

  test('says that the source fails, without its address', () async {
    down = true;
    await subject.open(TitleKind.film);
    expect(subject.failed, isTrue);
    final film = VideoTitle(
      sourceId: 's1',
      id: '7',
      kind: TitleKind.film,
      name: 'Été',
    );
    await expectLater(
      subject.details(film),
      throwsA(isA<SourceException>()
          .having((e) => '$e', 'text', isNot(contains('secret')))),
    );
  });
}
