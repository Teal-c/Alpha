import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/storage/picture_store.dart';

void main() {
  late Directory folder;
  late HttpServer server;
  late PictureStore subject;
  late String address;
  var asked = 0;
  var status = 200;

  Future<void> written() => Future.delayed(const Duration(milliseconds: 150));

  setUp(() async {
    asked = 0;
    status = 200;
    folder = Directory.systemTemp.createTempSync('alpha');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      asked++;
      request.response.statusCode = status;
      request.response.add(List.filled(1000, asked));
      await request.response.close();
    });
    address = 'http://127.0.0.1:${server.port}';
    subject = PictureStore(most: 5000)..openIn(folder);
  });

  tearDown(() async {
    subject.close();
    await written();
    await server.close(force: true);
    folder.deleteSync(recursive: true);
  });

  List<File> files() => [
        for (final entry
            in Directory('${folder.path}/cache/images').listSync(recursive: true))
          if (entry is File) entry,
      ];

  test('asks once, for two places and for the next start', () async {
    final [one, two] = await Future.wait(
      [subject.bytes('$address/a'), subject.bytes('$address/a')],
    );
    expect(one, two);
    await written();
    final next = PictureStore()..openIn(folder);
    addTearDown(next.close);
    expect(await next.bytes('$address/a'), one);
    expect(asked, 1);
    // The address, which may hold a password, is not in the name.
    expect(files().single.path, isNot(contains('127')));
  });

  test('an old picture is asked again, kept when nobody answers', () async {
    await subject.bytes('$address/a');
    await written();
    files().single.setLastModifiedSync(
          DateTime.now().subtract(const Duration(days: 90)),
        );
    status = 404;
    expect((await subject.bytes('$address/a')).first, 1);
    expect(asked, 2);
    status = 200;
    expect((await subject.bytes('$address/a')).first, 3);
  });

  test('a refusal is not kept', () async {
    status = 404;
    await expectLater(subject.bytes('$address/a'), throwsException);
    status = 200;
    expect(await subject.bytes('$address/a'), hasLength(1000));
  });

  test('the oldest ones leave first', () async {
    for (var i = 0; i < 7; i++) {
      await subject.bytes('$address/$i');
      await written();
      files()
          .where((f) => f.readAsBytesSync().first == i + 1)
          .single
          .setLastModifiedSync(DateTime(2026, 1, 1 + i));
    }
    await subject.tidy();
    expect(
      {for (final f in files()) f.readAsBytesSync().first},
      {4, 5, 6, 7},
    );
  });
}
