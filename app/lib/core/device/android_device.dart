import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../storage/key_secret_box.dart';
import '../storage/secret_box.dart';
import '../update/android_installer.dart';
import '../update/update_installer.dart';
import 'device.dart';

/// Answered by MainActivity.kt.
const androidChannel = MethodChannel('alpha/android');

class AndroidDevice implements Device {
  AndroidDevice._(Map<String, Object?> told)
      : data = Directory(p.join(told['data']! as String, 'donnees')),
        name = told['name']! as String,
        touch = told['touch'] as bool? ?? false,
        box = KeySecretBox(told['key']! as Uint8List),
        installer = AndroidInstaller(
          androidChannel,
          Directory(told['cache']! as String),
        );

  static Future<AndroidDevice> read() async => AndroidDevice._(
        (await androidChannel.invokeMapMethod<String, Object?>('device'))!,
      );

  @override
  final Directory data;
  @override
  final String name;
  @override
  final SecretBox box;
  @override
  final UpdateInstaller installer;
  @override
  final bool touch;
}
