import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/profiles.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/sync/shared_entries.dart';

import 'devices.dart';

void main() {
  final service = Service(8102);
  setUpAll(service.start);
  tearDownAll(() async {
    await service.stop();
    service.clean();
  });

  Directory place() {
    final folder = Directory.systemTemp.createTempSync('alpha-profils');
    addTearDown(() {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });
    return folder;
  }

  Future<Device> open(Directory folder, [String profile = Profile.mainId]) async {
    final made = Device(folder, service.uri, profile: profile);
    addTearDown(made.stop);
    await made.start();
    return made;
  }

  /// As when the person chooses someone else.
  Future<Device> change(Device from, String profile) async {
    await from.account.leave();
    await from.profiles.settled;
    await from.stop();
    return open(from.folder, profile);
  }

  test('each profile has its own choices, here and on another device',
      () async {
    await service.signUp('un@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('un@exemple.fr', password);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    pc.watch('f', 40);
    final other = pc.profiles.add('Camille');

    pc = await change(pc, other.id);
    expect(pc.library.sources, hasLength(1));
    expect(pc.library.isFavourite(pc.channel('s1/1')), isFalse);
    expect(pc.watched('s1/film:f'), isNull);
    pc.library.toggleFavourite(pc.channel('s1/2'));
    pc.library.rename(pc.channel('s1/1'), 'La Une');
    pc.watch('f', 10);
    await pc.account.sync();

    // A new device opens on the first profile, then on the other.
    var tv = await open(place());
    await tv.account.signIn('un@exemple.fr', password);
    await pumpEventQueue();
    expect([for (final p in tv.profiles.all) p.name], ['Principal', 'Camille']);
    expect(tv.library.isFavourite(tv.channel('s1/1')), isTrue);
    expect(tv.library.isFavourite(tv.channel('s1/2')), isFalse);
    expect(tv.channel('s1/1').name, 'La Une', reason: 'shared by all');
    expect(tv.watched('s1/film:f')?.at, const Duration(minutes: 40));
    tv = await change(tv, other.id);
    expect(tv.library.isFavourite(tv.channel('s1/1')), isFalse);
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
    expect(tv.watched('s1/film:f')?.at, const Duration(minutes: 10));

    // Back on the PC, the first one is as it was left.
    pc = await change(pc, Profile.mainId);
    expect(pc.library.isFavourite(pc.channel('s1/1')), isTrue);
    expect(pc.library.isFavourite(pc.channel('s1/2')), isFalse);
    expect(pc.channel('s1/1').name, 'La Une');
    expect(pc.watched('s1/film:f')?.at, const Duration(minutes: 40));
  });

  test('what changes elsewhere in a closed profile waits for it', () async {
    await service.signUp('deux@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('deux@exemple.fr', password);
    pc.library
      ..toggleFavourite(pc.channel('s1/1'))
      ..toggleFavourite(pc.channel('s1/2'));
    final other = pc.profiles.add('Camille');
    await pc.account.sync();
    pc = await change(pc, other.id);

    final tv = await open(place());
    await tv.account.signIn('deux@exemple.fr', password);
    await pumpEventQueue();
    tv.library.toggleFavourite(tv.channel('s1/1'));
    await tv.account.sync();

    // Received while another profile is open, kept through a restart.
    await pc.account.sync();
    pc = await change(pc, other.id);
    pc = await change(pc, Profile.mainId);
    expect(pc.library.isFavourite(pc.channel('s1/1')), isFalse);
    expect(pc.library.isFavourite(pc.channel('s1/2')), isTrue);
    await pc.account.sync();
    await tv.account.sync();
    expect(tv.library.isFavourite(tv.channel('s1/1')), isFalse);
  });

  test('changes made without the network leave from another profile', () async {
    await service.signUp('trois@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('trois@exemple.fr', password);
    final other = pc.profiles.add('Camille');
    await pc.account.sync();
    await service.stop();
    pc.library.toggleFavourite(pc.channel('s1/2'));
    pc = await change(pc, other.id);
    await service.start(again: true);
    await pc.account.sync();

    final tv = await open(place());
    await tv.account.signIn('trois@exemple.fr', password);
    await pumpEventQueue();
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
  });

  test('with ticked groups, nothing else exists in the profile', () async {
    await service.signUp('quatre@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('quatre@exemple.fr', password);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    final child = pc.profiles.add('Léo');
    pc.profiles.put(child.withPicked(true).withCode('0420'));
    pc = await change(pc, child.id);
    expect(pc.library.allGroups, hasLength(1), reason: 'to choose from');
    expect(pc.library.byKey('s1/1'), isNull);
    expect(pc.library.shown, isEmpty);
    expect(pc.library.visible, isEmpty);
    pc.library.setGroupHidden((source: 's1', name: 'G'), false);
    expect(pc.library.visible, hasLength(2));
    await pc.account.sync();

    var tv = await open(place());
    await tv.account.signIn('quatre@exemple.fr', password);
    await pumpEventQueue();
    expect(tv.profiles.of(child.id).code, '0420');
    // What is ticked for one hides nothing from the other.
    expect(tv.library.shown, hasLength(2));
    expect(tv.library.isGroupHidden((source: 's1', name: 'G')), isFalse);
    tv = await change(tv, child.id);
    expect(tv.library.visible, hasLength(2));
    expect(tv.library.favourites, isEmpty);
  });

  test('a profile removed elsewhere does not come back', () async {
    await service.signUp('cinq@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('cinq@exemple.fr', password);
    final other = pc.profiles.add('Camille');
    pc = await change(pc, other.id);
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await pc.account.sync();

    final tv = await open(place());
    await tv.account.signIn('cinq@exemple.fr', password);
    await pumpEventQueue();
    tv.account.forget(other.id);
    tv.profiles.remove(tv.profiles.of(other.id));
    await tv.account.sync();

    // Still open on the PC, where something changes once more.
    await pc.account.sync();
    expect(pc.profiles.has(other.id), isFalse);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    await pc.account.sync();
    pc = await change(pc, Profile.mainId);
    await pc.profiles.settled;
    expect(Directory('${pc.folder.path}/profils').listSync(), isEmpty);

    final box = await open(place());
    await box.account.signIn('cinq@exemple.fr', password);
    await box.account.leave();
    final file = box.store.readAccount();
    expect(file!.known.keys.where(SharedEntries.isOfProfiles), isEmpty);
  });

  test('lost files come back, and erase nothing', () async {
    await service.signUp('six@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('six@exemple.fr', password);
    final other = pc.profiles.add('Léo');
    pc.profiles.put(other.withPicked(true).withCode('1234'));
    pc.library.toggleFavourite(pc.channel('s1/1'));
    await pc.account.sync();
    pc = await change(pc, other.id);
    pc.library.setGroupHidden((source: 's1', name: 'G'), false);
    await pc.account.sync();
    await pc.account.leave();
    await pc.stop();
    File('${pc.folder.path}/profils.dat').deleteSync();
    File('${pc.folder.path}/preferences.json').deleteSync();

    pc = await open(pc.folder);
    expect([for (final p in pc.profiles.all) p.name], ['Principal', 'Léo']);
    expect(pc.profiles.of(other.id).code, '1234');
    expect(pc.library.isFavourite(pc.channel('s1/1')), isTrue);
    pc = await change(pc, other.id);
    expect(pc.library.visible, hasLength(2));
  });

  test('the first start after an older version asks for the profiles again',
      () async {
    await service.signUp('sept@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('sept@exemple.fr', password);
    pc.library.toggleFavourite(pc.channel('s1/1'));
    final other = pc.profiles.add('Camille');
    pc.account.give(other.id, SharedEntries.hiddenGroup, ['#s1/live:G']);
    await pc.account.sync();
    await pc.account.leave();
    await pc.stop();
    // An older version keeps the entries, and knows nothing of profiles.
    final file = File('${pc.folder.path}/compte.dat');
    final json = jsonDecode(file.readAsStringSync()) as Map;
    file.writeAsStringSync(jsonEncode(json..remove('aside')));
    File('${pc.folder.path}/profils.dat').deleteSync();

    pc = await open(pc.folder);
    expect([for (final p in pc.profiles.all) p.name], ['Principal', 'Camille']);
    expect(pc.library.isFavourite(pc.channel('s1/1')), isTrue);
    pc = await change(pc, other.id);
    expect(pc.library.shown, isEmpty);
  });

  test('two profiles share the settings without losing their choices',
      () async {
    final folder = place();
    final store = Device(folder, service.uri).store;
    await store.savePreferences(Preferences(
      favourites: {'s1/1'}, names: {'s1/1': 'La Une'}, volume: 30,
    ));
    final other = store.of('abc');
    final read = await other.loadPreferences();
    expect(read.favourites, isEmpty);
    expect(read.names, {'s1/1': 'La Une'});
    expect(read.volume, 30);
    await other.savePreferences(Preferences(
      favourites: {'s1/2'}, names: {'s1/1': 'Une'}, volume: 60,
    ));
    final first = await store.loadPreferences();
    expect(first.favourites, {'s1/1'});
    expect(first.names, {'s1/1': 'Une'});
    expect(first.volume, 60);
    expect((await other.loadPreferences()).favourites, {'s1/2'});
  });

  test('both ways of choosing the groups keep their list', () async {
    await service.signUp('huit@exemple.fr');
    var pc = await open(place());
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.signIn('huit@exemple.fr', password);
    const group = (source: 's1', name: 'G');
    pc.library.setGroupHidden(group, true);
    expect(pc.library.shown, isEmpty);
    // The first profile may do it too, while it is open.
    pc.library.rule(picked: true, guarded: false);
    expect(pc.library.byKey('s1/1'), isNull);
    pc.library.setGroupHidden(group, false);
    expect(pc.library.shown, hasLength(2));
    await pc.account.sync();
    pc.library.rule(picked: false, guarded: false);
    expect(pc.library.shown, isEmpty, reason: 'still hidden there');
    expect(pc.library.byKey('s1/1'), isNotNull);

    final tv = await open(place());
    await tv.account.signIn('huit@exemple.fr', password);
    await pumpEventQueue();
    expect(tv.library.shown, isEmpty);
    tv.library.rule(picked: true, guarded: false);
    expect(tv.library.shown, hasLength(2));
  });

  test('the ticked groups of an older account are kept', () async {
    final folder = place();
    final store = Device(folder, service.uri).store.of('leo');
    Directory('${folder.path}/profils/leo').createSync(recursive: true);
    File('${folder.path}/profils/leo/preferences.json')
        .writeAsStringSync('{"hiddenGroups":["#s1/live:G"]}');
    final library = Library(store, picked: true);
    await library.start();
    expect(library.pickedGroups, {'#s1/live:G'});
    expect(library.hiddenGroups, isEmpty);
    await library.settled;
    library.dispose();
  });

  test('a code to enter, to leave, for both or none', () async {
    final folder = place();
    final profiles = Profiles(Device(folder, service.uri).store);
    final main = profiles.all.first;
    final leo = profiles.add('Léo');
    Profile now(Profile p) => profiles.of(p.id);
    List<String> locks(Profile p) =>
        [for (final lock in profiles.locksOf(now(p))) lock.id];
    expect(locks(main) + locks(leo), isEmpty, reason: 'never required');

    profiles
      ..put(leo.withCode('1111').withUse(CodeUse.leave))
      ..opened(leo.id);
    expect(locks(leo), isEmpty);
    expect(locks(main), [leo.id]);
    // Alpha closed and opened again is not a way out.
    await profiles.settled;
    final again = Profiles(SettingsStore(folder, ClearBox()));
    expect([for (final l in again.locksOf(again.all.first)) l.id], [leo.id]);
    profiles.left();
    expect(locks(main) + locks(leo), isEmpty);
    // Left with its code, then closed before another one opens: locked again.
    await profiles.settled;
    final closed = Profiles(SettingsStore(folder, ClearBox()));
    expect([for (final l in closed.locksOf(closed.all.first)) l.id], [leo.id]);

    profiles.put(now(leo).withUse(CodeUse.enter));
    expect(locks(leo), [leo.id]);
    expect(locks(main), isEmpty);
    profiles
      ..put(now(leo).withUse(CodeUse.both))
      ..put(main.withCode('2222').withUse(CodeUse.enter))
      ..opened(leo.id);
    expect(locks(leo), [leo.id]);
    expect(locks(main), [leo.id, main.id], reason: 'one code each');
    profiles.put(now(main).withCode('1111'));
    expect(locks(main), [leo.id], reason: 'the same digits once');

    // Alone and with a code to enter, the first one is asked for too.
    profiles.remove(now(leo));
    expect(profiles.asks, isTrue);
    expect(locks(main), [main.id]);
    profiles.put(now(main).withCode(null));
    expect(profiles.asks, isFalse);
    await profiles.settled;
  });

  test('the code rests after five wrong ones', () async {
    final profiles = Profiles(Device(place(), service.uri).store);
    profiles.put(profiles.all.first.withCode('1234'));
    final main = profiles.all.first;
    for (var i = 0; i < 5; i++) {
      expect(profiles.opens(main, '0000'), isFalse);
    }
    expect(profiles.rest, isNotNull);
    expect(profiles.opens(main, '1234'), isFalse);
    await profiles.settled;
  });
}
