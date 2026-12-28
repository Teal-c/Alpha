import 'dart:io';

import '../storage/secret_box.dart';
import '../update/update_installer.dart';
import 'android_device.dart';
import 'linux_device.dart';
import 'windows_device.dart';

/// What each system does its own way.
abstract interface class Device {
  /// Sources, preferences and caches.
  Directory get data;

  /// Seals the passwords for this device only.
  SecretBox get box;

  /// Shown in the list of devices of the account.
  String get name;
  UpdateInstaller get installer;

  /// Driven with a finger: neither a remote nor a mouse.
  bool get touch;
}

Future<Device> thisDevice() async {
  if (Platform.isWindows) return WindowsDevice();
  if (Platform.isAndroid) return AndroidDevice.read();
  if (Platform.isLinux) return LinuxDevice.read();
  throw UnsupportedError('Not ready for ${Platform.operatingSystem}');
}
