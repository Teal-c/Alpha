import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/sync/vault.dart';

void main() {
  // Written by scripts/vecteurs-coffre.mjs with the code of the pages.
  final given = jsonDecode(
    File('test/core/vault_vectors.json').readAsStringSync(),
  ) as Map;
  final sealed = given['item'] as Map;
  final item = (id: sealed['id'] as String, data: sealed['data'] as String);

  test('opens what the pages of the account have sealed', () async {
    final credentials = given['credentials'] as Map;
    final clock = Stopwatch()..start();
    final keys = await PasswordKeys.derive(
      given['password'] as String,
      credentials['salt'] as String,
      credentials['iterations'] as int,
    );
    printOnFailure('${clock.elapsedMilliseconds} ms');
    expect(keys.authKey, credentials['authKey']);
    final vault = await keys.unwrap(credentials['wrappedKey'] as String);
    expect(vault.dataKey, given['dataKey']);
    final clear = await vault.open(item);
    expect(clear.collection, given['collection']);
    expect(clear.key, given['key']);
    expect(clear.value, given['value']);
    expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
    // ignore: avoid_print
    print('DUREE ${clock.elapsedMilliseconds} ms');
  });

  test('seals under the same name, never twice the same text', () async {
    final vault = await Vault.from((given['dataKey'] as List).cast<int>());
    final one = await vault.seal('source', given['key'] as String, {'a': 1});
    final two = await vault.seal('source', given['key'] as String, {'a': 1});
    expect(one.id, item.id);
    expect(one.data, isNot(two.data));
    expect((await vault.open(one)).value, {'a': 1});
    // Moved under another name, an entry no longer opens.
    expect(() => vault.open((id: '0' * 32, data: one.data)), throwsA(anything));
  });
}
