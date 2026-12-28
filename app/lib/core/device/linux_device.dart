import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../storage/key_secret_box.dart';
import '../storage/secret_box.dart';
import '../update/linux_installer.dart';
import '../update/update_installer.dart';
import 'device.dart';

/// In a Flatpak, XDG_DATA_HOME is a folder of Alpha alone, in the home of the
/// person: see flatpak/local.alpha.tv.yml.
class LinuxDevice implements Device {
  LinuxDevice._(this._home, Uint8List key) : box = KeySecretBox(key);

  static Future<LinuxDevice> read() async {
    final env = Platform.environment;
    // ALPHA_DOSSIER keeps a trial away from the Alpha of this PC.
    final home = env['ALPHA_DOSSIER'] ??
        p.join(
          env['XDG_DATA_HOME'] ?? p.join(env['HOME']!, '.local', 'share'),
          'alpha',
        );
    return LinuxDevice._(home, await _keyIn(home));
  }

  static const _size = 32;

  /// Made once. The runner lets nobody but the person read what Alpha writes
  /// (umask in linux/runner/main.cc).
  static Future<Uint8List> _keyIn(String home) async {
    final file = File(p.join(home, 'cle'));
    if (await file.exists()) {
      final key = await file.readAsBytes();
      if (key.length == _size) return key;
    }
    final random = Random.secure();
    final key = Uint8List.fromList(
      [for (var i = 0; i < _size; i++) random.nextInt(256)],
    );
    await file.parent.create(recursive: true);
    // Whole or not at all: half a key would lose everything it sealed.
    final part = File('${file.path}.part');
    await part.writeAsBytes(key, flush: true);
    await part.rename(file.path);
    return key;
  }

  final String _home;

  @override
  Directory get data => Directory(p.join(_home, 'donnees'));

  @override
  final SecretBox box;

  @override
  String get name => Platform.localHostname;

  @override
  final UpdateInstaller installer = const LinuxInstaller();

  @override
  bool get touch => false;
}
