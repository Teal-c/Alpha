import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/sync/access.dart';
import 'package:alpha/core/sync/account_client.dart';
import 'package:alpha/core/sync/account_sync.dart';

import 'devices.dart';

void main() {
  final service = Service(8099);
  setUpAll(service.start);
  tearDownAll(() async {
    await service.stop();
    service.clean();
  });

  Directory place() {
    final folder = Directory.systemTemp.createTempSync('alpha-acces');
    addTearDown(() => folder.deleteSync(recursive: true));
    return folder;
  }

  Access access(Directory folder) =>
      Access(SettingsStore(folder, ClearBox()), device: 'Essai');

  /// As a profile closes: nothing is being written any more.
  Future<void> close(Device device) async {
    await device.account.leave();
    await device.stop();
    await device.profiles.settled;
  }

  Matcher fails(AccountFailure failure) => throwsA(
      isA<AccountException>().having((e) => e.failure, 'failure', failure));

  test('closed until the right password, then open at each start', () async {
    await service.signUp('un@exemple.fr');
    final folder = place();
    final first = access(folder);
    expect(first.isOpen, isFalse);
    await expectLater(
      first.signIn(service.uri, 'un@exemple.fr', 'un autre'),
      fails(AccountFailure.refused),
    );
    await expectLater(
      first.signIn(service.uri, 'personne@exemple.fr', password),
      fails(AccountFailure.refused),
    );
    expect(first.isOpen, isFalse);
    expect(access(folder).isOpen, isFalse);
    await first.signIn(service.uri, ' Un@exemple.fr', password);
    expect(first.isOpen, isTrue);
    expect(first.isNew, isTrue);
    expect(access(folder).isOpen, isTrue);
  });

  test('an address without a site of Alpha says so, and is not kept', () async {
    final other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    other.listen((request) => request.response
      ..write('bonjour')
      ..close());
    final address = Uri.parse('http://127.0.0.1:${other.port}');
    final folder = place();
    final it = access(folder);
    await expectLater(
      it.signIn(address, 'a@b.fr', password),
      fails(AccountFailure.stranger),
    );
    await other.close(force: true);
    await expectLater(
      it.signIn(address, 'a@b.fr', password),
      fails(AccountFailure.unreachable),
    );
    expect(it.site, isNull);
  });

  test('the site is known again after signing out', () async {
    await service.signUp('quatre@exemple.fr');
    final folder = place();
    final it = access(folder);
    await it.signIn(service.uri, 'quatre@exemple.fr', password);
    await SettingsStore(folder, ClearBox()).saveAccount(null);
    expect(access(folder).isOpen, isFalse);
    expect(access(folder).site, service.uri);
  });

  test('a damaged file, or none, opens nothing', () async {
    final folder = place();
    File('${folder.path}/compte.dat').writeAsStringSync('abîmé');
    expect(access(folder).isOpen, isFalse);
  });

  test('signed out from elsewhere, closed until the password; what waited '
      'is still sent', () async {
    await service.signUp('deux@exemple.fr');
    final folder = place();
    await access(folder).signIn(service.uri, 'deux@exemple.fr', password);
    final pc = Device(folder, service.uri);
    await pc.start();
    await pc.library.addSource(sourceOf('s1'));
    await pc.account.sync();
    expect(pc.account.status, SyncStatus.ready);
    final (:client, :token, vault: _) = pc.account.opened!;
    await client.signOut(token);
    pc.library.toggleFavourite(pc.channel('s1/2'));
    await pc.account.sync();
    expect(pc.account.status, SyncStatus.expired);
    await close(pc);

    final again = access(folder);
    expect(again.isOpen, isFalse);
    expect(again.email, 'deux@exemple.fr');
    await again.signIn(service.uri, 'deux@exemple.fr', password);
    expect(again.isNew, isFalse);
    final back = Device(folder, service.uri);
    await back.start();
    await close(back);

    final other = place();
    await access(other).signIn(service.uri, 'deux@exemple.fr', password);
    final tv = Device(other, service.uri);
    await tv.start();
    await pumpEventQueue();
    expect(tv.library.isFavourite(tv.channel('s1/2')), isTrue);
    await close(tv);
  });

  test('signing out tells the service before it is heard here', () async {
    await service.signUp('trois@exemple.fr');
    final folder = place();
    await access(folder).signIn(service.uri, 'trois@exemple.fr', password);
    final pc = Device(folder, service.uri);
    await pc.start();
    final token = pc.account.opened!.token;
    Future<void>? closing;
    pc.account.addListener(() {
      if (pc.account.status == SyncStatus.signedOut) {
        closing ??= pc.account.leave();
      }
    });
    await pc.account.signOut();
    await closing;
    await expectLater(
      AccountClient(service.uri).items(token, 0),
      fails(AccountFailure.expired),
    );
    expect(access(folder).isOpen, isFalse);
    expect(access(folder).email, isNull);
    await close(pc);
  });
}
