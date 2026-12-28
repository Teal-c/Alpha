import 'dart:typed_data';

/// Encrypts data for the current user of the current device.
abstract interface class SecretBox {
  Uint8List seal(Uint8List clear);

  /// Throws a [SecretBoxException] when the data comes from another account.
  Uint8List open(Uint8List sealed);
}

class SecretBoxException implements Exception {
  const SecretBoxException();
}
