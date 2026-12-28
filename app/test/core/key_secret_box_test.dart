import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/storage/key_secret_box.dart';
import 'package:alpha/core/storage/secret_box.dart';

void main() {
  final key = Uint8List.fromList(List.generate(32, (i) => i));
  final clear = utf8.encode('mot de passe é');

  test('opens what it sealed, never twice the same', () {
    final box = KeySecretBox(key);
    final sealed = box.seal(clear);
    expect(sealed.length, clear.length + 28);
    expect(sealed, isNot(box.seal(clear)));
    expect(KeySecretBox(key).open(sealed), clear);
  });

  test('refuses another key, a changed or a cut content', () {
    final sealed = KeySecretBox(key).seal(clear);
    for (final (box, content) in [
      (KeySecretBox(Uint8List(32)), sealed),
      (KeySecretBox(key), Uint8List.fromList(sealed)..[14] ^= 1),
      (KeySecretBox(key), Uint8List.sublistView(sealed, 0, 9)),
    ]) {
      expect(() => box.open(content), throwsA(isA<SecretBoxException>()));
    }
  });
}
