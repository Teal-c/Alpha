import 'dart:io';

class InstallNotAllowed implements Exception {
  const InstallNotAllowed();
}

/// How a new version takes the place of this one, on each system.
abstract interface class UpdateInstaller {
  /// As written in the sheet of the version: "windows", "android" or "linux".
  String get platform;

  /// Where the package is downloaded.
  File get package;

  /// Whether Alpha brings the new version in itself. If not, the person is
  /// only told how to.
  bool get byItself;

  /// Whether the new version opens by itself once installed.
  bool get reopens;

  /// Makes the checked package ready. Throws a [FileSystemException] when the
  /// folder cannot be written, a [FormatException] for a wrong package.
  Future<void> prepare();

  /// Hands over to the new version. True when this application must now close.
  /// Throws [InstallNotAllowed] when the person has a setting to change first.
  Future<bool> install();

  /// Removes what an earlier update left.
  Future<void> clean();
}
