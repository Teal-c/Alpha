import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';

import 'core/device/device.dart';
import 'core/network/chosen_dns.dart';
import 'core/storage/settings_store.dart';
import 'core/sync/site_address.dart';
import 'core/update/device_updater.dart';
import 'playback/playback.dart';
import 'ui/alpha_app.dart';

/// The site proposed at the first sign-in, for someone who builds Alpha for
/// their own people. Empty: the person types it.
const _site = String.fromEnvironment('ALPHA_SITE');

Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final device = await thisDevice();
  final store = SettingsStore(device.data, device.box);
  // Before the first connection.
  useDns((await store.loadPreferences()).dns);
  if (Platform.isAndroid) {
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  }
  runApp(
    AlphaApp(
      store: store,
      playback: Playback(),
      site: siteIn(_site),
      deviceName: device.name,
      touch: device.touch,
      updater: updaterOf(device, arguments)?..start(),
    ),
  );
}
