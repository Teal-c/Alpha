import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/agenda.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/catchup.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/programme.dart';
import 'package:alpha/core/storage/secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/ui/layers/guide_grid.dart';
import 'package:material_ui/material_ui.dart';

class _NoBox implements SecretBox {
  @override
  open(sealed) => sealed;
  @override
  seal(clear) => clear;
}

void main() {
  // What is left of a programme gets narrower as time goes by.
  testWidgets('a cell holds in the grid at any minute', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha');
    addTearDown(() => folder.deleteSync(recursive: true));
    final agenda = Agenda(SettingsStore(folder, _NoBox()), onDue: (_) {});
    addTearDown(agenda.dispose);
    final item = LibraryChannel(
      's',
      Channel(
        id: 'a',
        name: 'Une chaîne au nom vraiment très long',
        streamUrl: Uri.parse('http://example.test/a.ts'),
        catchup: const Catchup(mode: CatchupMode.xtream, days: 7),
      ),
    );
    final start = DateTime.utc(2026, 12, 26, 20);
    final programme = Programme(
      guideId: 'a',
      title: 'Un titre assez long pour ne jamais tenir',
      start: start,
      stop: start.add(const Duration(minutes: 40)),
    );
    for (var minute = 0; minute < 40; minute++) {
      await tester.pumpWidget(MaterialApp(
        home: Material(
          child: SizedBox(
            height: 52,
            child: GuideRow(
              agenda: agenda,
              item: item,
              programmes: [programme],
              origin: start.add(Duration(minutes: minute)),
              now: start.add(const Duration(minutes: 45)),
              number: '214',
              favourite: true,
              playing: true,
              selected: null,
              rowSelected: false,
              onTap: (_) {},
              onOptions: (_) {},
            ),
          ),
        ),
      ));
      expect(tester.takeException(), isNull, reason: 'minute $minute');
    }
  });
}
