import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/update/package_file.dart';
import 'package:alpha/core/update/updater.dart';
import 'package:alpha/core/update/windows_installer.dart';

void main() {
  late Directory folder;
  late HttpServer server;
  late SimpleKeyPair pair;
  late String key;
  final served = <String, List<int>>{};

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('alpha-maj');
    pair = await Ed25519().newKeyPair();
    key = base64Url.encode((await pair.extractPublicKey()).bytes);
    served.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      final body = served[request.uri.pathSegments.last];
      request.response
        ..statusCode = body == null ? 404 : 200
        ..add(body ?? const [])
        ..close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  Future<void> publish(
    List<int> package, {
    int build = 5,
    String platform = 'windows',
    SimpleKeyPair? signedBy,
    List<int>? sent,
  }) async {
    final file = File('${folder.path}/publie')..writeAsBytesSync(package);
    final payload = jsonEncode({
      'app': 'alpha',
      'platform': platform,
      'version': '0.5.0',
      'build': build,
      'file': 'alpha-windows-0.5.0.exe',
      'size': package.length,
      'sha256': await fingerprintOf(file),
      'notes': ['Nouveauté'],
    });
    final signature =
        await Ed25519().sign(utf8.encode(payload), keyPair: signedBy ?? pair);
    served['windows.json'] = utf8.encode(jsonEncode({
      'payload': payload,
      'signature': base64Encode(signature.bytes),
    }));
    served['alpha-windows-0.5.0.exe'] = sent ?? package;
  }

  Updater updater({int build = 4}) {
    final made = Updater(
      server: Uri.parse('http://127.0.0.1:${server.port}'),
      version: '0.4.0',
      build: build,
      installer: WindowsInstaller(folder),
      key: key,
    );
    addTearDown(made.dispose);
    return made;
  }

  final good = List.filled(5000, 7);

  test('a newer signed version is found and brought in', () async {
    await publish(good);
    final it = updater();
    await it.check();
    expect(it.status, UpdateStatus.available);
    expect(it.release!.notes, ['Nouveauté']);
    await it.download();
    expect(it.failure, isNull);
    expect(it.status, UpdateStatus.ready);
    expect(it.installer.package.readAsBytesSync(), good);
  });

  test('the same or an older version is not proposed, nor none at all',
      () async {
    final it = updater(build: 5);
    await it.check(asked: true);
    expect(it.status, UpdateStatus.current);
    await publish(good);
    await it.check(asked: true);
    expect(it.waiting, isFalse);
    expect(it.status, UpdateStatus.current);
  });

  test('another key, another system or another file are refused', () async {
    await publish(good, signedBy: await Ed25519().newKeyPair());
    final it = updater();
    await it.check(asked: true);
    expect((it.waiting, it.failure), (false, UpdateFailure.damaged));

    await publish(good, platform: 'android');
    await it.check(asked: true);
    expect((it.waiting, it.failure), (false, UpdateFailure.damaged));

    await publish(good, sent: [...good]..[60] ^= 1);
    await it.check(asked: true);
    await it.download();
    expect(it.failure, UpdateFailure.damaged);
    expect(it.status, UpdateStatus.available);
  });

  test('without the network, silent unless asked', () async {
    final it = updater();
    await server.close(force: true);
    await it.check();
    expect(it.failure, isNull);
    await it.check(asked: true);
    expect(it.failure, UpdateFailure.unreachable);
  });
}
