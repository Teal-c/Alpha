import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/settings.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';

void main() {
  test('reads the preferences of the first version', () async {
    final folder = Directory.systemTemp.createTempSync('alpha');
    addTearDown(() => folder.deleteSync(recursive: true));
    File('${folder.path}/preferences.json').writeAsStringSync(
      '{"favourites":["s/a"],"hiddenGroups":["G"],"history":["s/b"],'
      '"order":"name","volume":55.0}',
    );
    final read =
        await SettingsStore(folder, WindowsSecretBox()).loadPreferences();
    expect(read.favourites, {'s/a'});
    expect(read.hiddenGroups, {'G'});
    expect(read.history, ['s/b']);
    expect(read.recentDates, isEmpty);
    expect(read.volume, 55);
    expect(read.settings.on(Setting.preview), isTrue);
  });
}
