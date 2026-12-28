import '../device/device.dart';
import 'release.dart';
import 'updater.dart';
import 'windows_installer.dart';

const _version = String.fromEnvironment('ALPHA_VERSION');
const _build = int.fromEnvironment('ALPHA_BUILD');

/// Null for a version made by hand, or without a key: it follows nothing.
Updater? updaterOf(Device device, List<String> arguments) {
  if (_build == 0 || releaseKey.isEmpty) return null;
  return Updater(
    version: _version,
    build: _build,
    installer: device.installer,
    failure:
        arguments.contains(updateFailedFlag) ? UpdateFailure.install : null,
  );
}
