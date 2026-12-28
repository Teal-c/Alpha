import 'dart:io';

import 'package:path/path.dart' as p;

import '../storage/secret_box.dart';
import '../storage/windows_secret_box.dart';
import '../update/update_installer.dart';
import '../update/windows_installer.dart';
import 'device.dart';

/// Installed for one Windows account: the application in its programs, and
/// what belongs to the person apart from it. The installer knows this place
/// too: installateur/alpha.iss.
class WindowsDevice implements Device {
  /// ALPHA_DOSSIER keeps a trial away from the Alpha of this PC.
  static final _home = Platform.environment['ALPHA_DOSSIER'] ??
      p.join(Platform.environment['LOCALAPPDATA']!, 'Alpha');

  @override
  final Directory data = Directory(p.join(_home, 'donnees'));

  @override
  final SecretBox box = WindowsSecretBox();

  @override
  String get name => Platform.localHostname;

  @override
  final UpdateInstaller installer =
      WindowsInstaller(Directory(p.join(_home, 'mise-a-jour')));

  @override
  bool get touch => false;
}
