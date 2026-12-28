import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/models/video_title.dart';
import 'package:alpha/core/sync/account_client.dart';
import 'package:alpha/core/sync/account_sync.dart';

import 'devices.dart';

void main() {
  final service = Service(8097);
  setUpAll(service.start);
  tearDownAll(() async {
    await service.stop();
    service.clean();
  });

  Future<Device> device([Directory? folder]) async {
    final place = folder ?? Directory.systemTemp.createTempSync('alpha-app');
    final made = Device(place, service.uri);
    addTearDown(() async {
      await made.stop();
      if (place.existsSync()) place.deleteSync(recursive: true);
    });
    await made.start();
    return made;
  }

  test('a new device finds sources, choices and positions', () async {
    await service.signUp('un@exemple.fr');
    final pc = await device();
    await pc.library.addSource(sourceOf('s1'));
    pc.library.toggleFavourite(pc.channel('s1/2'));
    pc.library.rename(pc.channel('s1/1'), 'La Une');
    pc.watch('f', 40);
    await pc.account.signIn('Un@exemple.fr ', password);
    expect(pc.account.status, SyncStatus.ready);

    final tv = await device();
    await tv.account.signIn('un@exemple.fr', password);
    expect(tv.library.sources.single.toJson(), sourceOf('s1').toJson());
    await pumpEventQueue();
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
    expect(tv.channel('s1/1').name, 'La Une');
    expect(tv.watched('s1/film:f')?.at, const Duration(minutes: 40));
    expect(tv.watched('s1/film:f')?.name, 'Film f');

    // The film goes on there, then back here; the favourite is taken away.
    tv.watch('f', 70);
    tv.library.toggleFavourite(tv.channel('s1/2'));
    await tv.account.sync();
    await pc.account.sync();
    expect(pc.watched('s1/film:f')?.at, const Duration(minutes: 70));
    expect(pc.library.isFavourite(pc.channel('s1/2')), isFalse);

    final text = latin1.decode(service.stored);
    for (final secret in ['secret-iptv', 'essai.test', 'Maison', 'La Une']) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('changes made without the network leave later, the latest wins',
      () async {
    await service.signUp('deux@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('deux@exemple.fr', password);
    await tv.account.signIn('deux@exemple.fr', password);
    await service.stop();
    pc.watch('f', 20);
    pc.library.setGroupHidden((source: 's1', name: 'G'), true);
    await pc.account.sync();
    expect(pc.account.status, SyncStatus.offline);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    tv.watch('f', 50);
    await service.start(again: true);
    await tv.account.sync();
    await pc.account.sync();
    await tv.account.sync();
    for (final one in [pc, tv]) {
      expect(one.watched('s1/film:f')?.at, const Duration(minutes: 50));
      expect(one.library.hiddenGroups, {'#s1/live:G'});
    }
  });

  test('the same source typed twice becomes one, its favourites kept',
      () async {
    await service.signUp('trois@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('trois@exemple.fr', password);
    await tv.library.addSource(sourceOf('autre'));
    tv.library.toggleFavourite(tv.channel('autre/2'));
    await tv.account.signIn('trois@exemple.fr', password);
    await pc.account.sync();
    for (final one in [pc, tv]) {
      expect(one.library.sources.map((s) => s.id), ['s1']);
      expect(one.library.isFavourite(one.channel('s1/2')), isTrue);
    }
  });

  test('a lost file is given back, and erases nothing elsewhere', () async {
    await service.signUp('quatre@exemple.fr');
    final folder = Directory.systemTemp.createTempSync('alpha-app');
    final before = await device(folder);
    await before.library.addSource(sourceOf('s1'));
    before.library.toggleFavourite(before.channel('s1/2'));
    before.watch('f', 30);
    await before.account.signIn('quatre@exemple.fr', password);
    // Closed, as the application is: one at a time on the same files.
    await before.stop();
    for (final name in ['sources.dat', 'preferences.json', 'videotheque.json']) {
      File('${folder.path}/$name').writeAsStringSync('abîmé');
    }
    final after = await device(folder);
    expect(after.library.sources.single.id, 's1');
    expect(after.library.preferences.favourites, {'s1/2'});
    expect(after.watched('s1/film:f')?.at, const Duration(minutes: 30));
  });

  test('a source removed or changed on the web follows', () async {
    await service.signUp('cinq@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('cinq@exemple.fr', password);
    await tv.account.signIn('cinq@exemple.fr', password);
    await tv.library.adopt([sourceOf('s1', password: 'neuf')], tv.library.preferences);
    await tv.account.sync();
    await pc.account.sync();
    expect(pc.library.sources.single.password, 'neuf');
    await tv.library.removeSource(tv.library.sources.single);
    await tv.account.sync();
    await pc.account.sync();
    expect(pc.library.sources, isEmpty);
  });

  test('the names of the groups reach the account, without a fight', () async {
    await service.signUp('dix@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('dix@exemple.fr', password);
    tv.group = 'Autre';
    await tv.account.signIn('dix@exemple.fr', password);
    for (var i = 0; i < 3; i++) {
      await tv.account.sync();
      await pc.account.sync();
    }
    final (:client, :token, :vault) = pc.account.opened!;
    Future<List<Object?>> lists() async => [
          for (final i in (await client.items(token, 0)).items)
            if (await vault.open(i.item)
                case (collection: 'groupNames', key: _, :final value))
              value,
        ];
    expect(await lists(), hasLength(1));
    final rev = (await client.items(token, 0)).rev;
    for (var i = 0; i < 3; i++) {
      await tv.account.sync();
      await pc.account.sync();
    }
    // Different lists on both sides, and nothing more to say.
    expect((await client.items(token, 0)).rev, rev);

    // Hidden on the web, films included: hidden here.
    final now = DateTime.now().millisecondsSinceEpoch;
    await client.push(token, [
      for (final key in ['G', '#film:Action'])
        (item: await vault.seal('hiddenGroup', key, true), at: now),
    ]);
    await pc.account.sync();
    expect(pc.library.hiddenGroups, {'G', '#film:Action'});
    expect(pc.catalogue.isHidden(TitleKind.film, (source: 's1', name: 'Action')), isTrue);
    expect(pc.catalogue.isHidden(TitleKind.series, (source: 's1', name: 'Action')), isFalse);
  });

  test('an entry of a newer version is kept', () async {
    await service.signUp('sept@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.account.signIn('sept@exemple.fr', password);
    await tv.account.signIn('sept@exemple.fr', password);
    final (:client, :token, :vault) = pc.account.opened!;
    final item = await vault.seal('nouveau', 'x', 1);
    await client.push(
      token,
      [(item: item, at: DateTime.now().millisecondsSinceEpoch)],
    );
    for (var i = 0; i < 2; i++) {
      await tv.account.sync();
      await pc.account.sync();
    }
    final page = await client.items(token, 0);
    final kept = page.items.singleWhere((i) => i.item.id == item.id);
    expect((await vault.open(kept.item)).value, 1);
  });

  test('one device at a time: the other is seen, then stopped', () async {
    await service.signUp('huit@exemple.fr');
    final pc = await device(), tv = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('huit@exemple.fr', password);
    await tv.account.signIn('huit@exemple.fr', password);
    expect(await tv.presence.others(), isEmpty);

    pc.play('s1/1');
    var stopped = '';
    pc.presence.onTaken = (by) {
      stopped = by;
      pc.presence.stopped();
    };
    await until(() async => (await tv.presence.others()).isNotEmpty);
    final there = (await tv.presence.others()).single;
    expect(there.what.name, 'Chaîne 1');
    expect(there.what.sourceId, 's1');

    await tv.presence.stopOthers([there.session]);
    expect(stopped, 'Essai');
    tv.play('s1/2');
    await until(() async => (await pc.presence.others()).isNotEmpty);
    expect((await pc.presence.others()).single.what.key, 's1/2');
    expect(await tv.presence.others(), isEmpty);
    await tv.presence.stopped();
    expect(await pc.presence.others(), isEmpty);
  });

  test('without the network, nothing gets in the way', () async {
    await service.signUp('neuf@exemple.fr');
    final pc = await device();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('neuf@exemple.fr', password);
    await service.stop();
    expect(await pc.presence.others(), isEmpty);
    await pc.presence.stopOthers([1]);
    pc.play('s1/1');
    await pc.presence.stopped();
    await service.start(again: true);
  });

  test('a wrong password changes nothing, signing out keeps the data',
      () async {
    await service.signUp('six@exemple.fr');
    final pc = await device();
    await pc.library.addSource(sourceOf('s1'));
    await expectLater(
      pc.account.signIn('six@exemple.fr', 'un autre'),
      throwsA(isA<AccountException>()
          .having((e) => e.failure, 'failure', AccountFailure.refused)),
    );
    expect(pc.account.status, SyncStatus.signedOut);
    await pc.account.signIn('six@exemple.fr', password);
    await pc.account.signOut();
    expect(pc.library.sources, hasLength(1));
    expect(pc.store.readAccount(), isNull);
  });
}
