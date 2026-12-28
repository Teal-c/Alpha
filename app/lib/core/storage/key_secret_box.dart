import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' as crypto;
import 'package:cryptography/dart.dart';

import 'secret_box.dart';

/// Seals with a key of 32 bytes that the system keeps: AES-GCM, as
/// nonce (12), content, tag (16).
class KeySecretBox implements SecretBox {
  KeySecretBox(Uint8List key) : _key = crypto.SecretKeyData(key);

  static const _nonce = 12;
  static const _tag = 16;
  static final _aes = DartAesGcm();

  final crypto.SecretKeyData _key;

  @override
  Uint8List seal(Uint8List clear) {
    final random = Random.secure();
    return _aes
        .encryptSync(
          clear,
          secretKeyData: _key,
          nonce: [for (var i = 0; i < _nonce; i++) random.nextInt(256)],
        )
        .concatenation();
  }

  @override
  Uint8List open(Uint8List sealed) {
    try {
      return Uint8List.fromList(_aes.decryptSync(
        crypto.SecretBox.fromConcatenation(
          sealed,
          nonceLength: _nonce,
          macLength: _tag,
        ),
        secretKeyData: _key,
      ));
    } on Object {
      throw const SecretBoxException();
    }
  }
}
