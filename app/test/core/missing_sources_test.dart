import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';

Source _source(String id) => Source(
      id: id,
      name: id,
      kind: SourceKind.xtream,
      location: '$id.test',
      username: 'demo',
      password: 'demo',
    );

void main() {
  late Directory folder;
  late Map<String, SourceFailure?> answers;
  late List<String> asked;
  final opened = <Library>[];

  setUp(() {
    folder = Directory.systemTemp.createTempSync('alpha');
    answers = {};
    asked = [];
  });
  tearDown(() async {
    for (final library in opened) {
      await library.settled;
      library.dispose();
    }
    opened.clear();
    folder.deleteSync(recursive: true);
  });

  Library library() {
    final made = Library(
      SettingsStore(folder, WindowsSecretBox()),
      loadSource: (source) async {
        asked.add(source.id);
        if (answers[source.id] case final failure?) {
          throw SourceException(failure);
        }
        return LoadedSource(
          channels: [
            Channel(id: '1', name: 'De ${source.id}', group: 'G', streamUrl: Uri()),
          ],
          guideUrls: const [],
        );
      },
      loadGuide: (_, _, _) async => [],
    );
    opened.add(made);
    return made;
  }

  Future<void> until(bool Function() done, {int seconds = 6}) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > Duration(seconds: seconds)) fail('too long');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  List<String> names(Library library) =>
      [for (final item in library.visible) item.name];

  /// "s1" was loaded once; "s2" came from the account since.
  Future<void> saved() async {
    final first = library();
    await first.start();
    await first.addSource(_source('s1'));
    await first.settled;
    await SettingsStore(folder, WindowsSecretBox())
        .saveSources([_source('s1'), _source('s2')]);
    asked.clear();
  }

  test('a new source that does not answer leaves the others in place',
      () async {
    await saved();
    answers = {'s1': SourceFailure.unreachable, 's2': SourceFailure.unreachable};
    final it = library();
    await it.start();
    expect(names(it), ['De s1']);
    await until(() => it.failures.isNotEmpty);
    expect(it.failures.keys, ['s2']);
    expect(asked, ['s2'], reason: 'the other one is known');
  });

  test('without the network at first, the channels come by themselves',
      () async {
    await saved();
    File('${folder.path}/cache/chaines.dat').deleteSync();
    answers = {'s1': SourceFailure.unreachable, 's2': SourceFailure.unreachable};
    final it = library();
    await it.start();
    expect(names(it), isEmpty);
    answers = {};
    await until(() => names(it).length == 2);
    expect(it.failures, isEmpty);
  });

  test('back in front, what is missing is asked at once, and only that',
      () async {
    await saved();
    answers = {'s2': SourceFailure.unreachable};
    final it = library();
    await it.start();
    await until(() => it.failures.isNotEmpty);
    answers = {};
    asked.clear();
    await it.askMissing();
    expect(names(it), ['De s1', 'De s2']);
    await it.askMissing();
    expect(asked, ['s2']);
  });

  test('a wrong password is not tried again and again', () async {
    await saved();
    answers = {'s2': SourceFailure.badCredentials};
    final it = library();
    await it.start();
    await until(() => it.failures.isNotEmpty);
    await it.askMissing();
    await Future<void>.delayed(const Duration(seconds: 4));
    expect(asked, ['s2']);
  });
}
