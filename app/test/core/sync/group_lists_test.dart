import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/catalogue.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/sync/group_lists.dart';

import '../catalogue_test.dart' show ClearBox, source;
import '../../temporary_folder.dart';

void main() {
  test('a long list goes in several parts, none too big, in order', () async {
    final names = [for (var i = 0; i < 1500; i++) 'Groupe numéro $i é'];
    final store = SettingsStore(temporaryFolder(), ClearBox());
    final library = Library(
      store,
      loadSource: (_) async => LoadedSource(
        guideUrls: const [],
        channels: [
          for (final name in names)
            Channel(id: name, name: name, streamUrl: Uri(), group: name),
        ],
      ),
    );
    final groups = GroupLists(library, Catalogue(library, store));
    addTearDown(groups.dispose);
    await library.addSource(source);
    expect(groups.parts.length, greaterThan(2));
    expect([for (final part in groups.parts.values) ...part], names);
    for (final part in groups.parts.values) {
      expect(utf8.encode(jsonEncode(part)).length, lessThan(12100));
    }
    expect(groups.isUnsure('s1/live/9'), isFalse);
    expect(groups.isUnsure('s1/film/0'), isTrue);
    expect(groups.isUnsure('partie/film/0'), isFalse);
    await store.settled;
  });
}
