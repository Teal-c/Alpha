import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:alpha/core/agenda.dart';
import 'package:alpha/core/catalogue.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/profiles.dart';
import 'package:alpha/core/sources/source_loader.dart';
import 'package:alpha/core/storage/secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/sync/account_client.dart';
import 'package:alpha/core/sync/account_sync.dart';
import 'package:alpha/core/sync/group_lists.dart';
import 'package:alpha/core/sync/now_playing.dart';
import 'package:alpha/core/sync/presence.dart';
import 'package:alpha/core/sync/shared_entries.dart';

class ClearBox implements SecretBox {
  @override
  Uint8List open(Uint8List sealed) => sealed;
  @override
  Uint8List seal(Uint8List clear) => clear;
}

const password = 'mot de passe essai';

Source sourceOf(String id, {String password = 'secret-iptv'}) => Source(
      id: id,
      name: 'Maison',
      kind: SourceKind.xtream,
      location: 'http://essai.test:8080',
      username: 'demo',
      password: password,
    );

/// One installation of the application, without its interface.
class Device {
  String group = 'G';
  Device(
    this.folder,
    Uri server, {
    http.Client? network,
    String profile = Profile.mainId,
  }) : store = SettingsStore(folder, ClearBox(), profile: profile) {
    profiles = Profiles(SettingsStore(folder, ClearBox()));
    library = Library(
      store,
      picked: profiles.of(profile).picked,
      loadSource: (source) async => LoadedSource(
        guideUrls: const [],
        channels: [
          for (final id in ['1', '2'])
            Channel(id: id, name: 'Chaîne $id', streamUrl: Uri(), group: group),
        ],
      ),
    );
    catalogue = Catalogue(library, store);
    agenda = Agenda(store, onDue: (_) {});
    account = AccountSync(
      client: AccountClient(server, client: network),
      store: store,
      entries: SharedEntries(
        library,
        catalogue,
        agenda,
        groups = GroupLists(library, catalogue),
        profiles,
        profile,
      ),
      device: 'Essai',
    );
    // As the application does.
    library.onSaved = account.touch;
    profiles.onSaved = account.touch;
    catalogue.watching
      ..onSaved = account.touch
      ..onMoved = account.touchLater;
  }

  final Directory folder;
  final SettingsStore store;
  late final Library library;
  late final Profiles profiles;
  late final Catalogue catalogue;
  late final Agenda agenda;
  late final AccountSync account;
  late final GroupLists groups;
  late final presence =
      Presence(() => account.opened, isLimited: (id) => id == 's1');

  void play(String id) => presence.playing(
        () => NowPlaying.channel(channel(id)),
      );

  Future<void> start() async {
    await library.start();
    await catalogue.watching.start();
    await account.start();
  }

  LibraryChannel channel(String id) => library.byKey(id)!;

  Watched? watched(String key) => catalogue.watching.of(key);

  void watch(String id, int minutes) => catalogue.watching.keep(
        Feature(
          key: 's1/film:$id',
          title: VideoTitle(
            sourceId: 's1', id: id, kind: TitleKind.film, name: 'Film $id',
          ),
          url: Uri(),
        ),
        Duration(minutes: minutes),
        const Duration(minutes: 90),
      );

  bool _stopped = false;

  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    presence.dispose();
    groups.dispose();
    account.dispose();
    await library.settled;
    library.dispose();
  }
}

/// The real service, on its own empty database.
class Service {
  late Process _process;
  late final Directory _folder;
  Service(this.port);

  /// The test files run at the same time: each its own.
  final int port;
  late final uri = Uri.parse('http://127.0.0.1:$port');

  Future<void> start({bool again = false}) async {
    if (!again) _folder = Directory.systemTemp.createTempSync('alpha-compte');
    _process = await Process.start(
      'node',
      ['../site/src/main.ts'],
      environment: {
        'PORT': '$port',
        'ALPHA_DATA_PATH': _folder.path,
      },
    );
    await _process.stdout.first;
  }

  Future<void> stop() async {
    _process.kill();
    await _process.exitCode;
  }

  /// Accounts are made by the pages, so with their code.
  Future<void> signUp(String email) async {
    final result = await Process.run('node', [
      '../scripts/creer-compte.mjs', '$uri', email, password, _folder.path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stderr}');
  }

  List<int> get stored => [
        for (final file in _folder.listSync().whereType<File>())
          ...file.readAsBytesSync(),
      ];

  void clean() => _folder.deleteSync(recursive: true);
}

Future<void> until(
  Future<bool> Function() done, {
  Duration limit = const Duration(seconds: 5),
}) async {
  final clock = Stopwatch()..start();
  while (!await done()) {
    if (clock.elapsed > limit) fail('too long');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
