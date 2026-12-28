import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/library_search.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/settings.dart';
import 'package:alpha/core/shelf.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/storage/secret_box.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/playback/watch_time.dart';

const source = Source(
  id: 's1',
  name: 'Essai',
  kind: SourceKind.xtream,
  location: 'example.test',
  username: 'demo',
  password: 'hush-hush',
);

Channel channel(String name, String group, [int? number]) => Channel(
      id: name,
      name: name,
      group: group,
      number: number,
      streamUrl: Uri.parse('https://example.test/$name'),
    );

void main() {
  late Directory folder;
  final opened = <Library>[];
  setUp(() => folder = Directory.systemTemp.createTempSync('alpha'));
  tearDown(() async {
    for (final library in opened) {
      await library.settled;
      library.dispose();
    }
    opened.clear();
    folder.deleteSync(recursive: true);
  });

  Library library({SourceLoader? loader}) {
    final library = Library(
        SettingsStore(folder, WindowsSecretBox()),
        loadSource: loader ??
            (_) async => LoadedSource(
                  channels: [channel('Météo', 'Infos'), channel('Jazz', 'Sons')],
                  guideUrls: const [],
                ),
        loadGuide: (_, _, _) async => [],
      );
    opened.add(library);
    return library;
  }

  test('keeps sources and favourites, without a readable password', () async {
    final first = library();
    await first.start();
    await first.addSource(source);
    first.toggleFavourite(first.visible.last);
    await first.settled;

    final bytes = File('${folder.path}/sources.dat').readAsBytesSync();
    expect(String.fromCharCodes(bytes), isNot(contains('hush')));

    final second = library(loader: (_) async => fail('Kept on the disk'));
    await second.start();
    second.show(Shelf.favourites);
    expect(second.sources.single.password, 'hush-hush');
    expect(second.visible.single.channel.name, 'Jazz');
  });

  test('searches without accents, and zaps around the end', () async {
    final subject = library();
    await subject.addSource(source);
    final finder = LibrarySearch(subject);
    await finder.find('meteo');
    expect(finder.channels.single.name, 'Météo');
    expect(subject.neighbour(subject.visible.last, 1), subject.visible.first);
    expect(subject.neighbour(subject.visible.first, -1), subject.visible.last);
  });

  test('hides groups, keeps history and finds the previous channel', () async {
    final subject = library();
    await subject.addSource(source);
    final [weather, jazz] = subject.visible;
    subject
      ..remember(weather)
      ..remember(jazz)
      ..watch(weather)
      ..watch(jazz)
      ..setGroupHidden((source: 's1', name: 'Sons'), true);
    expect(subject.visible, [weather]);
    expect(subject.groups, [(source: 's1', name: 'Infos')]);
    expect(subject.previousChannel, weather);
    subject.show(Shelf.history);
    expect(subject.visible, [jazz, weather]);
    subject.clearHistory();
    expect(subject.visible, [jazz], reason: 'the one being watched stays');
    subject
      ..show(Shelf.all)
      ..setAllGroupsHidden(false)
      ..sortBy(ChannelOrder.name);
    expect(subject.visible, [jazz, weather]);
  });

  test('the groups of two sources with the same names stay apart', () async {
    final subject = library();
    await subject.start();
    // Hidden by an older version, for every source.
    subject.hiddenGroups = {'Sons', '#film:Action'};
    await subject.addSource(source);
    final other = Source.fromJson({...source.toJson(), 'id': 's2', 'name': 'Bis'});
    const here = (source: 's1', name: 'Sons');
    const there = (source: 's2', name: 'Sons');
    expect(subject.groups, [(source: 's1', name: 'Infos')]);
    expect(subject.nameAmongSources('s1'), isNull);

    await subject.addSource(other);
    expect(subject.nameAmongSources('s2'), 'Bis');
    expect(subject.isGroupHidden(here), isTrue, reason: 'still hidden');
    expect(subject.isGroupHidden(there), isFalse, reason: 'a new one shows');
    expect(subject.hiddenGroups, {'#s1/live:Sons', '#s1/film:Action'});
    expect([for (final c in subject.visible) c.key],
        ['s1/Météo', 's2/Météo', 's2/Jazz']);
    subject.show(const Shelf.group(there));
    expect(subject.visible.single.key, 's2/Jazz');

    // One shown again leaves the other as it was.
    subject.hiddenGroups = {'Sons'};
    subject.setGroupHidden(here, false);
    expect(subject.hiddenGroups, {'#s2/live:Sons'});
    subject.setGroupHidden(there, false);
    expect(subject.hiddenGroups, isEmpty);

    // The account knows the source under another name.
    subject.setGroupHidden(there, true);
    await subject.moveSource(
      subject.sources.last,
      Source.fromJson({...other.toJson(), 'id': 's3'}),
    );
    expect(subject.isGroupHidden((source: 's3', name: 'Sons')), isTrue);
  });

  test('a changed source keeps what was chosen there', () async {
    var asked = 0;
    final subject = library(loader: (s) async {
      asked++;
      if (s.password == 'faux') {
        throw const SourceException(SourceFailure.refused);
      }
      return LoadedSource(
        channels: [channel('Météo', 'Infos'), channel('Jazz', 'Sons')],
        guideUrls: const [],
      );
    });
    await subject.start();
    asked = 0;
    await subject.addSource(source);
    subject.toggleFavourite(subject.visible.last);
    // Whatever list is open, for the band.
    expect(subject.favourites.single.name, 'Jazz');
    Source changed(Map<String, String> values) =>
        Source.fromJson({...source.toJson(), ...values});
    await expectLater(
      subject.updateSource(changed({'password': 'faux'})),
      throwsA(isA<SourceException>()),
    );
    expect(subject.sources.single.password, 'hush-hush');
    await subject.updateSource(changed({'password': 'neuf'}));
    expect(subject.sources.single.password, 'neuf');
    expect(asked, 3);
    // A new name needs no answer from the server.
    await subject.updateSource(changed({'password': 'neuf', 'name': 'Salon'}));
    expect(asked, 3);
    expect(subject.sources.single.name, 'Salon');
    subject.show(Shelf.favourites);
    expect(subject.visible.single.name, 'Jazz');
  });

  test('a channel is a recent one after a while, and not for ever', () async {
    final it = library();
    await it.addSource(source);
    final [weather, jazz] = it.visible;
    List<String> names() => [for (final c in it.recents) c.name];
    LibraryChannel? watched = jazz;
    final time = WatchTime(it, () => watched);
    addTearDown(time.dispose);
    void minutes(int count) {
      for (var i = 0; i < count * 12; i++) {
        time.count();
      }
    }

    // Half an hour, in two times. A pause does not count.
    minutes(20);
    expect(it.recents, isEmpty);
    expect(it.lastChannel, jazz, reason: 'opened again at the next start');
    watched = null;
    minutes(20);
    watched = weather;
    minutes(1);
    expect(it.recents, isEmpty);
    expect(it.lastChannel, weather);
    watched = jazz;
    minutes(11);
    expect(names(), ['Jazz']);

    // The choice of the person.
    it.choose(Setting.recentAfter, 1);
    watched = weather;
    minutes(2);
    expect(names(), ['Météo', 'Jazz']);

    // A day later, unless told to keep them.
    final old = DateTime.now().subtract(const Duration(hours: 25));
    final choices = it.preferences;
    await it.adopt(
      it.sources,
      choices.withHistory(
        choices.history,
        {...choices.recentDates, jazz.key: old.millisecondsSinceEpoch},
      ),
    );
    expect(names(), ['Météo']);
    expect(it.sizeOf(Shelf.history), 1);
    it.choose(Setting.recentHours, 48);
    expect(names(), ['Météo', 'Jazz']);
    it.choose(Setting.recentHours, 0);
    expect(names(), ['Météo', 'Jazz']);

    // From a version without dates: they count from now.
    it.choose(Setting.recentHours, 24);
    await it.adopt(it.sources, choices.withHistory([jazz.key], const {}));
    expect(names(), ['Jazz']);
  });

  test('the last favourite watched comes first in the band', () async {
    final it = library(
      loader: (_) async => LoadedSource(
        channels: [for (final n in ['A', 'B', 'C', 'D']) channel(n, 'G')],
        guideUrls: const [],
      ),
    );
    await it.start();
    await it.addSource(source);
    final [a, b, c, d] = it.visible;
    [a, b, c].forEach(it.toggleFavourite);
    String order() => it.favouritesByUse.map((c) => c.name).join();
    Future<void> watch(LibraryChannel item) async {
      it
        ..watch(item)
        ..rememberLast(item);
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }

    expect(order(), 'ABC', reason: 'never watched: as in the list');
    await watch(c);
    expect(order(), 'CAB');
    await watch(b);
    expect(order(), 'BCA');
    // One that is not a favourite, then becomes one while watched.
    await watch(d);
    expect(order(), 'BCA');
    it.toggleFavourite(d);
    expect(order(), 'DBCA');
    // The other lists keep their order.
    expect(it.favourites.map((c) => c.name).join(), 'ABCD');
    expect(it.preferences.playedAt.keys, isNot(contains(a.key)));
  });

  test('follows a channel chosen elsewhere in its own group', () async {
    final it = library(
      loader: (_) async => LoadedSource(
        channels: [
          channel('Info 1', 'Infos'),
          channel('Info 2', 'Infos'),
          channel('Sport 1', 'Sports'),
          channel('Sport 2', 'Sports'),
        ],
        guideUrls: const [],
      ),
    );
    await it.start();
    await it.addSource(source);
    final sport = it.byKey('s1/Sport 1')!;
    it
      ..toggleFavourite(sport)
      ..toggleFavourite(it.byKey('s1/Info 1')!);

    // The open list has it: nothing changes.
    it.follow(sport, leavesPicks: true);
    expect(it.shelf, Shelf.all);

    // Chosen in the favourites, one stays there. From the band, no.
    it.show(Shelf.favourites);
    it.follow(sport);
    expect(it.shelf, Shelf.favourites);
    it.follow(sport, leavesPicks: true);
    expect(it.shelf, Shelf.group(sport.group));
    expect(it.neighbour(sport, 1)?.name, 'Sport 2');

    // Another group was open: its neighbours, not the first of that group.
    it.show(Shelf.group(it.byKey('s1/Info 1')!.group));
    it.follow(sport);
    expect(it.neighbour(sport, 1)?.name, 'Sport 2');
  });

  test('numbers the channels by group, or as the source does', () async {
    final it = library(
      loader: (_) async => LoadedSource(
        channels: [
          channel('Info 1', 'Infos', 534),
          channel('Info 2', 'Infos', 535),
          channel('Sport 1', 'Sports', 610),
          channel('Sport 2', 'Sports', 611),
          channel('Sport 3', 'Sports', 612),
        ],
        guideUrls: const [],
      ),
    );
    await it.start();
    await it.addSource(source);
    List<int?> numbers() => [for (final c in it.visible) it.numberOf(c)];
    LibraryChannel named(String name) => it.byKey('s1/$name')!;

    expect(numbers(), [1, 2, 3, 4, 5]);
    it.show(Shelf.group((source: 's1', name: 'Sports')));
    expect(numbers(), [1, 2, 3]);
    expect(it.byNumber(2), named('Sport 2'));
    expect(it.byNumber(4), isNull);
    expect(it.byNumber(0), isNull);
    // Watched from another list: its place in its own group.
    expect(it.numberOf(named('Info 2')), 2);
    // No hole where a channel is hidden.
    it.setChannelHidden(named('Sport 1'), true);
    expect(it.numberOf(named('Sport 3')), 2);
    expect(it.byNumber(1), named('Sport 2'));
    expect(it.numberOf(named('Sport 1')), isNull);

    it.choose(Setting.numbers, Setting.sourceNumbers);
    expect(numbers(), [611, 612]);
    expect(it.byNumber(534), named('Info 1'));
    it.choose(Setting.numbers, Setting.noNumbers);
    expect(it.showsNumbers, isFalse);
    expect(numbers(), [null, null]);
    expect(it.byNumber(1), named('Sport 2'));
  });

  test('the "yes" of older versions gives the numbers by group', () {
    expect(Settings({'numbers': 1})[Setting.numbers], Setting.placeNumbers);
    expect(Settings({'numbers': 0})[Setting.numbers], Setting.noNumbers);
  });

  test('renames and hides a channel, and keeps both', () async {
    final first = library();
    await first.start();
    await first.addSource(source);
    final [weather, jazz] = first.visible;
    first
      ..rename(weather, '  Ciel  ')
      ..setChannelHidden(jazz, true)
      ..choose(Setting.replayMinutes, 5);
    await first.settled;
    final second = library();
    await second.start();
    expect(second.visible.single.name, 'Ciel');
    expect(second.settings.replayStep, const Duration(minutes: 5));
    second
      ..rename(second.visible.single, '')
      ..showHiddenChannels();
    expect([for (final c in second.visible) c.name], ['Météo', 'Jazz']);
    await second.settled;
  });

  test('keeps the last channels of a source that fails', () async {
    var broken = false;
    final subject = library(
      loader: (_) async => broken
          ? throw const SourceException(SourceFailure.unreachable)
          : LoadedSource(
              channels: [channel('Jazz', 'Sons')],
              guideUrls: const [],
            ),
    );
    await subject.addSource(source);
    broken = true;
    await subject.refresh();
    expect(subject.visible.single.name, 'Jazz');
    expect(subject.failures.keys, ['s1']);
    await subject.settled;
  });

  test('does not save a source that fails', () async {
    final subject = library(
      loader: (_) async =>
          throw const SourceException(SourceFailure.badCredentials),
    );
    await expectLater(
      subject.addSource(source),
      throwsA(isA<SourceException>()),
    );
    expect(subject.sources, isEmpty);
    expect(folder.listSync(), isEmpty);
  });

  test('refuses damaged secrets', () {
    expect(
      () => WindowsSecretBox().open(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<SecretBoxException>()),
    );
  });
}
