import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'update_installer.dart';

/// Android installs by itself, after asking the person.
class AndroidInstaller implements UpdateInstaller {
  AndroidInstaller(this._channel, Directory cache)
      : package = File(p.join(cache.path, 'mise-a-jour.apk'));

  final MethodChannel _channel;

  @override
  String get platform => 'android';

  @override
  final File package;

  @override
  bool get byItself => true;

  @override
  bool get reopens => false;

  @override
  Future<void> prepare() async {}

  @override
  Future<bool> install() async {
    switch (await _channel.invokeMethod<String>('install', package.path)) {
      case 'cancelled':
        return false;
      case 'permission':
        throw const InstallNotAllowed();
      default:
        throw const FileSystemException('install');
    }
  }

  @override
  Future<void> clean() async {
    if (await package.exists()) await package.delete();
  }
}
