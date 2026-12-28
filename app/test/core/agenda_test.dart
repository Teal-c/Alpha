import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/agenda.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/programme.dart';
import 'package:alpha/core/storage/secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';

class _PlainBox implements SecretBox {
  @override
  Uint8List open(Uint8List sealed) => sealed;
  @override
  Uint8List seal(Uint8List clear) => clear;
}

final item = LibraryChannel(
  's',
  Channel(
    id: 'a',
    name: 'Info: 24/7',
    streamUrl: Uri.parse('http://example.test/a.ts'),
  ),
);

void main() {
  test('leaves out the recordings planned by older versions', () {
    Map<String, Object?> saved(String kind) => {
          'kind': kind,
          'channel': 's/a',
          'title': kind,
          'start': '2026-12-26T20:00:00.000Z',
          'stop': '2026-12-26T21:00:00.000Z',
        };
    final plans = Plan.read([saved('recording'), saved('reminder')]);
    expect(plans.single.title, 'reminder');
    expect(Plan.read([plans.single.toJson()]).single.title, 'reminder');
  });

  test('runs a plan once at its time, and drops what is over', () async {
    final folder = Directory.systemTemp.createTempSync('alpha');
    addTearDown(() => folder.deleteSync(recursive: true));
    final due = <String>[];
    final agenda = Agenda(
      SettingsStore(folder, _PlainBox()),
      onDue: (plan) => due.add(plan.title),
    );
    final start = DateTime.utc(2026, 12, 26, 20);
    Programme programme(String title, int hour) => Programme(
          guideId: 'a',
          title: title,
          start: start.add(Duration(hours: hour)),
          stop: start.add(Duration(hours: hour + 1)),
        );
    agenda
      ..add(item, programme('First', 0))
      ..add(item, programme('Second', 2))
      ..add(item, programme('Third', 4))
      ..check(start.subtract(const Duration(seconds: 1)));
    expect(due, isEmpty);
    agenda
      ..check(start)
      ..check(start);
    expect(due, ['First']);
    agenda.check(start.add(const Duration(hours: 4)));
    expect(due, ['First', 'Third']);
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
}
