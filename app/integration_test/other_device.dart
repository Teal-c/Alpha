import 'dart:io';

import 'package:alpha/core/agenda.dart';
import 'package:alpha/core/catalogue.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/profiles.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/sync/account_client.dart';
import 'package:alpha/core/sync/account_sync.dart';
import 'package:alpha/core/sync/group_lists.dart';
import 'package:alpha/core/sync/now_playing.dart';
import 'package:alpha/core/sync/presence.dart';
import 'package:alpha/core/sync/shared_entries.dart';

/// Another device of the same account, without its picture.
class OtherDevice {
  OtherDevice(Directory folder, Uri server) {
    final store = SettingsStore(folder, WindowsSecretBox());
    library = Library(store);
    final catalogue = Catalogue(library, store);
    _account = AccountSync(
      client: AccountClient(server),
      store: store,
      entries: SharedEntries(
        library,
        catalogue,
        Agenda(store, onDue: (_) {}),
        groups = GroupLists(library, catalogue),
        profiles = Profiles(store),
      ),
      device: 'Salon',
    );
    library.onSaved = _account.touch;
    presence = Presence(() => _account.opened, isLimited: (_) => true)
      ..onTaken = (by) {
        stoppedBy = by;
        presence.stopped();
      };
  }

  late final Library library;
  late final Profiles profiles;
  late final AccountSync _account;
  late final GroupLists groups;
  late final Presence presence;
  String? stoppedBy;

  Future<void> signIn(String email, String password) =>
      _account.signIn(email, password);

  Future<void> sync() => _account.sync();

  void play(String sourceId, String id, String name) {
    final item = LibraryChannel(
      sourceId,
      Channel(id: id, name: name, streamUrl: Uri()),
    );
    presence.playing(() => NowPlaying.channel(item));
  }

  /// As a person does, after the question.
  Future<void> takeOver(String sourceId, String id, String name) async {
    final others = await presence.others();
    await presence.stopOthers([for (final other in others) other.session]);
    play(sourceId, id, name);
  }

  void dispose() {
    presence.dispose();
    groups.dispose();
    _account.dispose();
  }
}
