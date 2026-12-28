import 'package:flutter/foundation.dart';

import '../storage/settings_store.dart';
import 'account_client.dart';
import 'account_file.dart';
import 'site_address.dart';
import 'vault.dart';

/// Opens an account with its password. What waited in [before] is kept when
/// it is the same account. Throws an [AccountException] when it cannot.
Future<({AccountFile account, Vault vault})> openAccount(
  AccountClient client,
  String email,
  String password, {
  required String device,
  AccountFile? before,
}) async {
  final address = email.trim().toLowerCase();
  final (:salt, :iterations) = await client.salt(address);
  final keys = await PasswordKeys.derive(password, salt, iterations);
  final (:token, :wrappedKey) =
      await client.signIn(address, keys.authKey, device);
  final vault = await keys.unwrap(wrappedKey);
  final same = before != null &&
      before.server == client.server &&
      before.email == address &&
      listEquals(before.dataKey, vault.dataKey);
  return (
    account: same
        ? (before..token = token)
        : AccountFile(
            server: client.server,
            email: address,
            token: token,
            dataKey: vault.dataKey,
          ),
    vault: vault,
  );
}

/// Alpha only works with an account. Once open on this device it stays so,
/// without the network too, until the account signs the device out.
class Access {
  /// Read at once: nothing may be shown before.
  Access(this._store, {required this._device, this._given})
      : _account = _store.readAccount() {
    _isOpen = _account?.token != null;
  }

  final SettingsStore _store;

  /// The site that this version was made for, if any.
  final Uri? _given;
  final String _device;
  AccountFile? _account;
  late bool _isOpen;

  bool get isOpen => _isOpen;

  /// The site of the account, or the one to propose: the last one used here,
  /// then the one that this version was made for. Never null once [isOpen].
  Uri? get site => _account?.server ?? siteIn(_store.readSite()) ?? _given;

  /// The account this device was signed out of, or null.
  String? get email => _account?.email;

  /// True until this device has received the account a first time.
  bool get isNew => !(_account?.joined ?? false);

  /// Throws an [AccountException], or a file error when it cannot be kept.
  Future<void> signIn(Uri site, String email, String password) async {
    final client = AccountClient(site);
    try {
      await client.recognise();
      final (:account, vault: _) = await openAccount(
        client,
        email,
        password,
        device: _device,
        before: _account,
      );
      await _store.saveSite(site);
      await _store.saveAccount(account);
      _account = account;
      _isOpen = true;
    } finally {
      client.close();
    }
  }

  /// Signed out, here or from elsewhere.
  void lock() {
    _account = _store.readAccount();
    _isOpen = false;
  }
}
