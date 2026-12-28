import 'dart:io';

import 'package:path/path.dart' as p;

import 'update_installer.dart';

/// Said by the installer to the version that it could not replace.
const updateFailedFlag = '--mise-a-jour-impossible';

/// Brings the installer of the new version, which waits for this one to close,
/// takes its place and opens it: see installateur/alpha.iss.
class WindowsInstaller implements UpdateInstaller {
  WindowsInstaller(this.folder);

  /// Only for the package.
  final Directory folder;

  @override
  String get platform => 'windows';

  @override
  bool get byItself => true;

  @override
  bool get reopens => true;

  @override
  File get package => File(p.join(folder.path, 'alpha-installation.exe'));

  @override
  Future<void> prepare() async {}

  @override
  Future<bool> install() async {
    await Process.start(
      package.path,
      const ['/SILENT', '/MISEAJOUR'],
      mode: ProcessStartMode.detached,
    );
    return true;
  }

  @override
  Future<void> clean() async {
    // The installer that opened this version may still be closing.
    for (var i = 0; i < 10 && await package.exists(); i++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      try {
        await package.delete();
      } on FileSystemException {
        // Tried again, now or at the next start.
      }
    }
  }
}
