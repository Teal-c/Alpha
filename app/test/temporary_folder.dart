import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Deleted after the test.
Directory temporaryFolder() {
  final folder = Directory.systemTemp.createTempSync('alpha-essai');
  addTearDown(() => folder.deleteSync(recursive: true));
  return folder;
}
