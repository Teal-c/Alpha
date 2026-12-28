import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

typedef SealedItem = ({String id, String data});
typedef ClearItem = ({String collection, String key, Object? value});

/// Seals everything before it leaves the device: the service only sees a proof
/// of the password and unreadable entries. The same steps are in the pages of
/// the account: site/web/vault.js.
class Vault {
  Vault._(this.dataKey, this._contentKey, this._idKey);

  static Future<Vault> from(List<int> dataKey) async => Vault._(
        dataKey,
        SecretKey(await _expand(dataKey, 'alpha/content')),
        SecretKey(await _expand(dataKey, 'alpha/id')),
      );

  final List<int> dataKey;
  final SecretKey _contentKey;
  final SecretKey _idKey;

  Future<String> idOf(String collection, String key) async {
    final mac = await Hmac.sha256()
        .calculateMac(utf8.encode('$collection\n$key'), secretKey: _idKey);
    return [
      for (final byte in mac.bytes.take(16))
        byte.toRadixString(16).padLeft(2, '0'),
    ].join();
  }

  /// A null value says that the entry was removed.
  Future<SealedItem> seal(String collection, String key, Object? value) async {
    final id = await idOf(collection, key);
    final clear = jsonEncode({'c': collection, 'k': key, 'v': value});
    return (id: id, data: await _seal(_contentKey, utf8.encode(clear), id));
  }

  Future<ClearItem> open(SealedItem item) async {
    final clear = await _open(_contentKey, item.data, item.id);
    final json = jsonDecode(utf8.decode(clear)) as Map;
    return (
      collection: json['c'] as String,
      key: json['k'] as String,
      value: json['v'],
    );
  }
}

/// The password gives two keys: one proves it, the other opens the vault.
class PasswordKeys {
  PasswordKeys._(this.authKey, this._wrapKey);

  /// Slow on purpose, so away from the interface.
  static Future<PasswordKeys> derive(
    String password,
    String salt,
    int iterations,
  ) async {
    final (auth, wrap) = await Isolate.run(() async {
      final master = await Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: iterations,
        bits: 256,
      ).deriveKeyFromPassword(password: password, nonce: base64.decode(salt));
      final bytes = await master.extractBytes();
      return (
        await _expand(bytes, 'alpha/auth'),
        await _expand(bytes, 'alpha/wrap'),
      );
    });
    return PasswordKeys._(base64.encode(auth), SecretKey(wrap));
  }

  final String authKey;
  final SecretKey _wrapKey;

  Future<Vault> unwrap(String wrappedKey) async =>
      Vault.from(await _open(_wrapKey, wrappedKey, 'alpha/key'));
}

final _cipher = AesGcm.with256bits();
final _random = Random.secure();

Future<List<int>> _expand(List<int> secret, String purpose) async {
  final key = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
    secretKey: SecretKey(secret),
    info: utf8.encode(purpose),
  );
  return key.extractBytes();
}

/// 12 random bytes, then the sealed text and its tag.
Future<String> _seal(SecretKey key, List<int> clear, String context) async {
  final box = await _cipher.encrypt(
    clear,
    secretKey: key,
    nonce: Uint8List.fromList(
      List.generate(12, (_) => _random.nextInt(256)),
    ),
    aad: utf8.encode(context),
  );
  return base64.encode(box.concatenation());
}

Future<List<int>> _open(SecretKey key, String text, String context) =>
    _cipher.decrypt(
      SecretBox.fromConcatenation(
        base64.decode(text),
        nonceLength: 12,
        macLength: 16,
      ),
      secretKey: key,
      aad: utf8.encode(context),
    );
