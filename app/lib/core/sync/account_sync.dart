import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../storage/settings_store.dart';
import 'access.dart';
import 'account_client.dart';
import 'account_file.dart';
import 'listener.dart';
import 'presence.dart';
import 'shared_entries.dart';
import 'vault.dart';

enum SyncStatus { signedOut, working, ready, offline, expired }

/// Keeps this device and the account alike. Without the network, everything
/// still works from the files of the device.
class AccountSync extends ChangeNotifier {
  AccountSync({
    required this._client,
    required this._store,
    required this._entries,
    required this._device,
  }) {
    _entries.groups
      ..onChanged = touch
      ..isShared = (prefix) =>
          _account?.known.keys
              .any((key) => SharedEntries.isGroupList(key, prefix)) ??
          false;
  }

  /// In case a change was missed: [_listener] hears the others at once.
  static const _every = Duration(minutes: 1);

  /// Changes often come by several; a playing film moves all the time.
  static const _gather = Duration(seconds: 2);
  static const _apart = Duration(seconds: 30);
  static const _perPush = 200;

  /// Signing out does not wait longer for the service.
  static const _farewell = Duration(seconds: 5);

  final AccountClient _client;
  final SettingsStore _store;
  final SharedEntries _entries;
  final String _device;
  AccountFile? _account;
  Vault? _vault;
  Timer? _timer;
  Timer? _soon;
  DateTime? _due;
  bool _taking = false;
  Future<void>? _running;
  bool _again = false;
  bool _closed = false;

  late final _listener = ChangeListener(
    isOpen: () => _account?.token != null && !_closed,
    ask: () async {
      final account = _account!;
      final page = await _client.items(account.token!, account.rev, wait: true);
      return page.items.isNotEmpty;
    },
    sync: () async {
      await sync();
      return status == SyncStatus.ready;
    },
  );

  SyncStatus status = SyncStatus.signedOut;
  DateTime? syncedAt;

  String? get email => _account?.email;
  Uri get server => _client.server;

  /// Everything needed to speak for this device, or null.
  OpenAccount? get opened {
    final (token, vault) = (_account?.token, _vault);
    return token == null || vault == null || _closed
        ? null
        : (client: _client, token: token, vault: vault);
  }

  Future<void>? _loaded;

  /// Reads the account kept on this device, without the network.
  Future<void> load() => _loaded ??= () async {
        final saved = _store.readAccount();
        if (saved == null || _closed) return;
        _vault = await Vault.from(saved.dataKey);
        _account = saved;
      }();

  Future<void> start() async {
    await load();
    final saved = _account;
    if (saved == null || _closed) return;
    await _takeAside(saved);
    // A lost or damaged file must never be taken for a wish to erase: this
    // device joins again, and gets everything back.
    if (_entries.missesFileOf(saved.known.keys)) saved.rejoin();
    if (saved.token == null) return _set(SyncStatus.expired);
    _tick();
    await sync();
    listen();
  }

  /// Throws an [AccountException] when the account cannot be opened.
  Future<void> signIn(String email, String password) async {
    final (:account, :vault) = await openAccount(
      _client,
      email,
      password,
      device: _device,
      before: _account,
    );
    _vault = vault;
    _account = account;
    _tick();
    await sync();
    listen();
  }

  /// The sources and the choices stay on this device.
  Future<void> signOut() async {
    final token = _account?.token;
    _listener.stop();
    _timer?.cancel();
    _soon?.cancel();
    await _running;
    _account = null;
    _vault = null;
    await _store.saveAccount(null);
    if (token != null) {
      try {
        await _client.signOut(token).timeout(_farewell);
      } on Exception {
        // The device is signed out all the same.
      }
    }
    // Told last: who hears it closes everything, the call above too.
    syncedAt = null;
    _set(SyncStatus.signedOut);
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(_every, (_) => unawaited(sync()));
  }

  /// Hears the other devices from now on, or no more while nobody looks.
  void listen() => _listener.start();
  void rest() => _listener.stop();

  /// Before leaving. Without an answer, the next start sends the rest.
  Future<void> finish() async {
    if (_account?.token == null) return;
    await sync().timeout(const Duration(seconds: 3), onTimeout: () {});
  }

  /// What came for this profile while another one was open.
  Future<void> _takeAside(AccountFile account) async {
    final mine = account.aside.where((key) => !_entries.isElsewhere(key)).toList();
    if (mine.isEmpty) return;
    String? textOf(EntryKey key) {
      final change = account.waiting[key];
      return change != null ? change.value : account.known[key];
    }

    await _apply({
      for (final key in mine)
        key: switch (textOf(key)) { null => null, final text => jsonDecode(text) },
    });
    account.aside.removeAll(mine);
    try {
      await _store.saveAccount(account);
    } on FileSystemException {
      // Taken once more at the next start.
    }
  }

  Future<void> _apply(Map<EntryKey, Object?> changes) async {
    _taking = true;
    try {
      await _entries.apply(changes);
    } finally {
      _taking = false;
    }
  }

  /// Gives a profile that is not open here something to start with.
  void give(String profile, String collection, Iterable<String> keys) {
    final account = _account;
    if (account == null) return;
    final at = DateTime.now().millisecondsSinceEpoch + account.ahead;
    for (final key in keys) {
      final entry = (
        collection: SharedEntries.nameIn(profile, collection),
        key: key,
      );
      account.waiting[entry] = (value: 'true', at: at);
      account.aside.add(entry);
    }
    touch();
  }

  /// Nothing is kept of a profile that was removed.
  void forget(String profile) {
    final account = _account;
    if (account == null) return;
    final at = DateTime.now().millisecondsSinceEpoch + account.ahead;
    bool isIts(EntryKey key) => SharedEntries.isOf(profile, key);
    for (final key in {...account.known.keys, ...account.waiting.keys}) {
      if (isIts(key)) account.waiting[key] = (value: null, at: at);
    }
    account.aside.removeWhere(isIts);
    touch();
  }

  /// Ends before another profile opens on the same files. What is still to be
  /// sent is written: the next one sends it.
  Future<void> leave() async {
    _listener.stop();
    _timer?.cancel();
    _soon?.cancel();
    // Ends the exchange that goes on.
    _client.close();
    await _running;
    final account = _account;
    _closed = true;
    if (account == null) return;
    if (account.joined) _notice(account, account.ahead);
    try {
      await _store.saveAccount(account);
    } on FileSystemException {
      // The profile finds its changes in its own files when it opens again.
    }
  }

  /// Something changed here: sends it in a moment.
  void touch() => _sendIn(_gather);

  /// A video moved on: sends it from time to time.
  void touchLater() {
    final last = syncedAt;
    final rest = last == null
        ? Duration.zero
        : _apart - DateTime.now().difference(last);
    _sendIn(rest > _gather ? rest : _gather);
  }

  void _sendIn(Duration delay) {
    // What comes from the account is written here too.
    if (_account?.token == null || _taking) return;
    final due = DateTime.now().add(delay);
    if ((_soon?.isActive ?? false) && !due.isBefore(_due!)) return;
    _soon?.cancel();
    _due = due;
    _soon = Timer(delay, () => unawaited(_sendChanges()));
  }

  /// The volume and the open list are written as well, but stay here.
  Future<void> _sendChanges() async {
    final account = _account;
    if (account == null) return;
    if (account.joined && _running == null) {
      _notice(account, account.ahead);
      if (account.waiting.isEmpty) return;
    }
    await sync();
  }

  /// One exchange at a time. Asked meanwhile, another follows.
  Future<void> sync() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      final (account, vault) = (_account, _vault);
      final token = account?.token;
      if (account == null || vault == null || token == null || _closed) return;
      _set(SyncStatus.working);
      // Dated now, even without the network.
      if (account.joined) _notice(account, account.ahead);
      try {
        final ahead = await _receive(account, vault, token);
        await _send(account, vault, token, ahead);
        account.joined = true;
        syncedAt = DateTime.now();
        _set(SyncStatus.ready);
      } on AccountException catch (error) {
        final expired = error.failure == AccountFailure.expired;
        if (expired) account.token = null;
        _set(expired ? SyncStatus.expired : SyncStatus.offline);
      }
      try {
        await _store.saveAccount(account);
      } on FileSystemException {
        // Held for a moment by another program: the next exchange writes it.
      }
    } while (_again && status == SyncStatus.ready);
  }

  /// Returns how many milliseconds the service is ahead of this clock.
  Future<int> _receive(AccountFile account, Vault vault, String token) async {
    final found = <EntryKey, ({Object? value, int at})>{};
    var rev = account.rev;
    ItemPage page;
    do {
      page = await _client.items(token, rev);
      for (final (:item, :at) in page.items) {
        final ClearItem clear;
        try {
          clear = await vault.open(item);
        } on Object {
          continue;
        }
        found[(collection: clear.collection, key: clear.key)] =
            (value: clear.value, at: at);
      }
      rev = page.rev;
    } while (page.more);
    final ahead =
        account.ahead = page.now - DateTime.now().millisecondsSinceEpoch;

    if (!account.joined) {
      await _entries.joinSources([
        for (final MapEntry(:key, :value) in found.entries)
          ?SharedEntries.sourceOf(key, value.value),
      ]);
    }
    _notice(account, ahead);
    final changes = <EntryKey, Object?>{};
    for (final MapEntry(:key, value: (:value, :at)) in found.entries) {
      final text = value == null ? null : jsonEncode(value);
      final same = account.known[key] == text;
      text == null ? account.known.remove(key) : account.known[key] = text;
      final mine = account.waiting[key];
      if (mine != null && mine.at > at) continue;
      account.waiting.remove(key);
      if (mine == null && same) continue;
      _entries.isElsewhere(key) ? account.aside.add(key) : changes[key] = value;
    }
    account.rev = rev;
    await _apply(changes);
    return ahead;
  }

  /// Compares what is here with what the account has.
  void _notice(AccountFile account, int ahead) {
    final here = _entries.read();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final key in {...here.keys, ...account.known.keys}) {
      if (!_entries.isKnown(key) || _entries.isUnsure(key)) continue;
      final value = here[key];
      final text = value == null ? null : jsonEncode(value);
      if (text == account.known[key]) {
        account.waiting.remove(key);
      } else if (!account.waiting.containsKey(key) ||
          account.waiting[key]!.value != text) {
        final when = SharedEntries.dateOf(key, value)?.millisecondsSinceEpoch;
        // A device that joins brings what is missing, and replaces nothing.
        final at = when ?? (account.joined ? now : 1 - ahead);
        account.waiting[key] = (value: text, at: at + ahead);
      }
    }
  }

  Future<void> _send(
    AccountFile account,
    Vault vault,
    String token,
    int ahead,
  ) async {
    _notice(account, ahead);
    final all = {...account.waiting}.entries.toList();
    for (var i = 0; i < all.length; i += _perPush) {
      final part = all.skip(i).take(_perPush);
      await _client.push(token, [
        for (final MapEntry(key: entry, value: change) in part)
          (
            item: await vault.seal(
              entry.collection,
              entry.key,
              change.value == null ? null : jsonDecode(change.value!),
            ),
            at: change.at,
          ),
      ]);
      for (final MapEntry(:key, value: change) in part) {
        change.value == null
            ? account.known.remove(key)
            : account.known[key] = change.value!;
        if (account.waiting[key] == change) account.waiting.remove(key);
      }
    }
  }

  void _set(SyncStatus value) {
    status = value;
    if (!_closed) notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    _listener.stop();
    _timer?.cancel();
    _soon?.cancel();
    _client.close();
    super.dispose();
  }
}
