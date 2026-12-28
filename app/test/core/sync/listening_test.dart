import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:alpha/core/sync/account_sync.dart';

import 'devices.dart';

/// Counts the questions about changes, and can hide that they may wait, as a
/// service of an older version.
class _Network extends http.BaseClient {
  _Network({this.old = false});

  final bool old;
  final _inner = http.Client();
  int asked = 0;
  int pushed = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request.url.path != '/api/items') return _inner.send(request);
    request.method == 'GET' ? asked++ : pushed++;
    if (!old || request.method != 'GET') return _inner.send(request);
    final since = request.url.queryParameters['since'];
    return _inner.send(
      http.Request('GET', request.url.replace(query: 'since=$since'))
        ..headers.addAll(request.headers),
    );
  }

  @override
  void close() => _inner.close();
}

void main() {
  final service = Service(8098);
  setUpAll(service.start);
  tearDownAll(() async {
    await service.stop();
    service.clean();
  });

  Future<Device> device(String email, {_Network? network}) async {
    final place = Directory.systemTemp.createTempSync('alpha-app');
    final made = Device(place, service.uri, network: network);
    addTearDown(() async {
      await made.stop();
      if (place.existsSync()) place.deleteSync(recursive: true);
    });
    await made.start();
    await made.account.signIn(email, password);
    return made;
  }

  /// Two devices that know the same source, at rest.
  Future<(Device, Device)> pair(
    String email, {
    _Network? first,
    _Network? second,
  }) async {
    await service.signUp(email);
    final pc = await device(email, network: first);
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.sync();
    final tv = await device(email, network: second);
    await until(() async => tv.library.byKey('s1/2') != null);
    return (pc, tv);
  }

  Future<Duration> delay(bool Function() done) async {
    final clock = Stopwatch()..start();
    await until(() async => done());
    return clock.elapsed;
  }

  test('a choice made on a device is on the other in a few seconds', () async {
    final (pc, tv) = await pair('vite@exemple.fr');
    pc.library.toggleFavourite(pc.channel('s1/2'));
    final there = await delay(() => tv.library.isFavourite(tv.channel('s1/2')));
    tv.library.setGroupHidden((source: 's1', name: 'G'), true);
    final back = await delay(() => pc.library.hiddenGroups.isNotEmpty);
    printOnFailure('$there, $back');
    // ignore: avoid_print
    print('ESSAI favori : ${there.inMilliseconds} ms, '
        'groupe masqué : ${back.inMilliseconds} ms');
    expect(there, lessThan(const Duration(seconds: 4)));
    expect(back, lessThan(const Duration(seconds: 4)));
  });

  test('a video tells where it is from time to time, and when it ends',
      () async {
    final network = _Network();
    final (pc, tv) = await pair('film@exemple.fr', first: network);
    // The names of the groups leave first.
    await Future<void>.delayed(const Duration(seconds: 3));
    final before = network.pushed;
    pc.watch('f', 40);
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(network.pushed, before);
    // Left: the other device must know where to go on.
    pc.catalogue.watching.save();
    await delay(() => tv.watched('s1/film:f') != null);
    expect(tv.watched('s1/film:f')?.at, const Duration(minutes: 40));
  });

  test('two devices at rest say nothing, and ask almost nothing', () async {
    final (one, two) = (_Network(), _Network());
    final (pc, tv) = await pair('repos@exemple.fr', first: one, second: two);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    pc.library.rename(pc.channel('s1/2'), 'La Deux');
    pc.library.remember(pc.channel('s1/1'));
    await delay(() => tv.library.preferences.history.isNotEmpty);
    await Future<void>.delayed(const Duration(seconds: 3));
    final before = (one.asked, one.pushed, two.asked, two.pushed);
    // Written, but it stays here.
    pc.library.rememberVolume(40);
    await Future<void>.delayed(const Duration(seconds: 5));
    expect((one.asked, one.pushed, two.asked, two.pushed), before);
  });

  test('the service back, changes go through again by themselves', () async {
    final (pc, tv) = await pair('retour@exemple.fr');
    await service.stop();
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await until(() async => pc.account.status == SyncStatus.offline);
    await service.start(again: true);
    await until(
      () async => tv.library.isFavourite(tv.channel('s1/2')),
      limit: const Duration(seconds: 12),
    );
    // The other one may hear it just before this exchange ends.
    await until(() async => pc.account.status == SyncStatus.ready);
  });

  test('a file held for a moment does not end the listening', () async {
    final (pc, tv) = await pair('fichier@exemple.fr');
    // A folder in its place: writing the account fails.
    final file = File('${tv.folder.path}/compte.dat');
    await tv.store.settled;
    file.deleteSync();
    final held = Directory(file.path)..createSync();
    File('${held.path}/x').writeAsStringSync('x');
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await delay(() => tv.library.isFavourite(tv.channel('s1/2')));
    held.deleteSync(recursive: true);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    await delay(() => tv.library.isFavourite(tv.channel('s1/1')));
    await until(() async => file.existsSync());
  });

  test('an older service is not asked again and again', () async {
    final network = _Network(old: true);
    final (pc, tv) = await pair('ancien@exemple.fr', second: network);
    await Future<void>.delayed(const Duration(seconds: 3));
    final before = network.asked;
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(network.asked, before);
    // As before, at the next exchange.
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await pc.account.sync();
    await tv.account.sync();
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
  });

  test('removed from the account, a device says so and asks no more', () async {
    final network = _Network();
    final (pc, tv) = await pair('retire@exemple.fr', second: network);
    final (:client, :token, vault: _) = tv.account.opened!;
    await client.signOut(token);
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await until(() async => tv.account.status == SyncStatus.expired);
    final before = network.asked;
    await Future<void>.delayed(const Duration(seconds: 7));
    expect(network.asked, before);
    expect(tv.library.sources, hasLength(1));
  });

  test('signed out or out of sight, a device hears nothing more', () async {
    final (pc, tv) = await pair('dehors@exemple.fr');
    tv.account.rest();
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(tv.library.isFavourite(tv.channel('s1/2')), isFalse);
    tv.account.listen();
    await delay(() => tv.library.isFavourite(tv.channel('s1/2')));
    await tv.account.signOut();
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
  });
}
