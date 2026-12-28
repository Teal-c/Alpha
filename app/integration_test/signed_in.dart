import 'dart:convert';
import 'dart:io';

import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/sync/access.dart';

/// The accounts are made by scripts/essai.sh.
final accounts = Uri.parse('http://127.0.0.1:8096');
const password = 'mot de passe tv';

/// A device where the account was opened before.
Future<void> signIn(Directory folder, String email) => Access(
      SettingsStore(folder, WindowsSecretBox()),
      device: 'Essai',
    ).signIn(accounts, email, password);

/// The account of this device, as if its site had always been [site].
void moveSite(Directory folder, Uri site) {
  final file = File('${folder.path}/compte.dat');
  final box = WindowsSecretBox();
  final json = jsonDecode(utf8.decode(box.open(file.readAsBytesSync()))) as Map;
  file.writeAsBytesSync(
    box.seal(utf8.encode(jsonEncode({...json, 'server': '$site'}))),
  );
}
