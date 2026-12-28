import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/library_search.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/programme.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/shelf.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/ui/messages.dart';

/// A large account: 20,000 channels in 300 groups, 400,000 programmes.
void main() {
  test('stays fluid with a very large source', () async {
    final folder = Directory.systemTemp.createTempSync('alpha');
    final midnight = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final library = Library(
      SettingsStore(folder, WindowsSecretBox()),
      loadSource: (_) async => LoadedSource(
        channels: [
          for (var i = 0; i < 20000; i++)
            Channel(
              id: 'c$i',
              name: 'Chaîne $i HD',
              group: 'Groupe ${i % 300}',
              guideId: 'g$i',
              streamUrl: Uri.parse('http://example.test/$i'),
            ),
        ],
        guideUrls: [Uri.parse('http://example.test/guide')],
      ),
      loadGuide: (_, _, _) async => [
        for (var c = 0; c < 4000; c++)
          for (var p = 0; p < 100; p++)
            Programme(
              guideId: 'g$c',
              title: 'Émission ${p % 7}',
              start: midnight.add(Duration(minutes: 30 * p)),
              stop: midnight.add(Duration(minutes: 30 * p + 30)),
            ),
      ],
    );
    addTearDown(() async {
      await library.settled;
      library.dispose();
      folder.deleteSync(recursive: true);
    });
    final watch = Stopwatch()..start();
    void measure(String what, int limit, void Function() action) {
      watch.reset();
      action();
      final time = watch.elapsedMicroseconds / 1000;
      // ignore: avoid_print
      print('VOLUME $what : ${time.toStringAsFixed(1)} ms');
      expect(time, lessThan(limit), reason: what);
    }

    await library.addSource(const Source(
      id: 's',
      name: 'Grande',
      kind: SourceKind.m3uUrl,
      location: 'http://example.test',
    ));
    while (library.guideStatus == GuideStatus.loading) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    // ignore: avoid_print
    print('VOLUME chargement : ${watch.elapsedMilliseconds} ms');
    // Twice: the first run also pays for the compilation.
    for (var turn = 0; turn < 2; turn++) {
      measure('changer de groupe', 60,
          () => library.show(
              const Shelf.group((source: 's', name: 'Groupe 7'))));
      measure('toutes les chaînes', 60, () => library.show(Shelf.all));
      measure('colonne des groupes', 16, () => groupEntries(library));
      measure('favori', 60, () => library.toggleFavourite(library.visible[9]));
      measure('récentes', 16, () => library.recents.length);
      measure('voisine', 16, () => library.neighbour(library.visible[9999], 1));
    }
    final search = LibrarySearch(library);
    watch.reset();
    await search.find('emission 3');
    // ignore: avoid_print
    print('VOLUME recherche : ${watch.elapsedMilliseconds} ms');
    expect(search.programmes, isNotEmpty);
  });
}
