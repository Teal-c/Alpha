import 'dart:io';

import 'update_installer.dart';

/// The system updates a Flatpak, never the application itself: Alpha only
/// says that a new version is there.
class LinuxInstaller implements UpdateInstaller {
  const LinuxInstaller();

  @override
  String get platform => 'linux';

  @override
  bool get byItself => false;

  @override
  bool get reopens => false;

  @override
  File get package => throw UnsupportedError('Updated by the system');

  @override
  Future<void> prepare() async => throw UnsupportedError('Updated by the system');

  @override
  Future<bool> install() async => false;

  @override
  Future<void> clean() async {}
}
