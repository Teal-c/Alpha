import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/settings.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/layers/channel_wall.dart';
import 'package:alpha/ui/layers/guide_layer.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/layers/home_rows.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/stage_page.dart';

import 'bar.dart';
import 'signed_in.dart';

/// The home page and the page of the channels, with the keys alone, then the
/// mouse.
void homeJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('home page first', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-accueil');
    addTearDown(() => folder.deleteSync(recursive: true));
    final box = WindowsSecretBox();
    await SettingsStore(folder, box).saveSources(const [
      Source(
        id: 'a',
        name: 'Maison',
        kind: SourceKind.xtream,
        location: 'http://127.0.0.1:8090',
        username: 'demo',
        password: 'demo',
      ),
    ]);
    await signIn(folder, 'accueil@exemple.fr');
    final playback = Playback();
    Future<void> launch() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(AlphaApp(
        key: UniqueKey(),
        store: SettingsStore(folder, box),
        playback: playback,
        site: Uri.parse('http://127.0.0.1:8096'),
      ));
    }

    Library library() =>
        tester.widget<StagePage>(find.byType(StagePage)).library;
    bool shows(String text) => find.text(text).evaluate().isNotEmpty;
    bool has(Type layer) => find.byType(layer).evaluate().isNotEmpty;
    HomePlace place() =>
        tester.widget<HomeLayer>(find.byType(HomeLayer)).place;
    bool plays(String name) =>
        playback.current?.name == name &&
        playback.status == PlaybackStatus.playing;

    Future<void> until(String what, bool Function() done) async {
      final watch = Stopwatch()..start();
      while (!done()) {
        if (watch.elapsed.inSeconds > 12) {
          await capture(tester, '40-echec');
          final texts = find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .nonNulls
              .join(' | ');
          fail('Not reached: $what\nOn screen: $texts');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      debugPrint('ESSAI $what : ${watch.elapsedMilliseconds} ms');
    }

    Future<void> press(LogicalKeyboardKey key, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        for (var wait = 0; wait < 5; wait++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }
    }

    const up = LogicalKeyboardKey.arrowUp;
    const down = LogicalKeyboardKey.arrowDown;
    const left = LogicalKeyboardKey.arrowLeft;
    const right = LogicalKeyboardKey.arrowRight;
    const ok = LogicalKeyboardKey.enter;
    const back = LogicalKeyboardKey.escape;

    // Never watched anything: no picture, and a way to the channels.
    await launch();
    await until('accueil', () => has(HomeLayer) && shows('Voir les chaînes'));
    await until('derniers ajouts',
        () => shows('Grand écran') && shows('Dernières séries ajoutées'));
    library().choose(Setting.recentAfter, 0);
    await capture(tester, '40-accueil-neuf');
    await press(ok);
    await until('page TV', () => has(ChannelWall) && shows('Barres étalon'));
    // The chosen channel is on the picture, at the top: the first one when
    // nothing plays, then those the person stays on.
    await until('aperçu de la première',
        () => plays('Mire couleur') && has(ChannelWall));
    await tester.pump(const Duration(milliseconds: 400));
    await capture(tester, '41-tv');
    // Only passing by: the picture stays.
    await press(right, 2);
    expect(plays('Mire couleur'), isTrue);
    // Gone to the groups before the time: nothing opens.
    await press(left, 3);
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(plays('Mire couleur'), isTrue);
    await press(right);
    await press(right);
    await until('aperçu suivant',
        () => plays('Barres étalon') && has(ChannelWall));
    await capture(tester, '41-tv-apercu');
    await press(left);
    await press(left);
    await press(left);
    await capture(tester, '41-tv-menu');
    await press(right, 2);
    await press(right);
    await until('retour sur la chaîne', () => plays('Barres étalon'));
    await press(ok);
    await until('chaîne en plein cadre',
        () => plays('Barres étalon') && !has(ChannelWall));

    // Back: always the home page, the channel goes on at the top.
    await leavePicture(tester, press);
    await until('accueil avec la chaîne', () => has(HomeLayer));
    expect(plays('Barres étalon'), isTrue);
    expect(place().row, isNull);
    await capture(tester, '42-accueil');
    await press(ok);
    await until('plein cadre', () => !has(HomeLayer));
    await leavePicture(tester, press);
    await press(LogicalKeyboardKey.keyF);
    expect(library().favourites.single.name, 'Barres étalon');
    await until('rangée des favoris', () => !shows('Voir les chaînes'));

    // Another channel: the first one is now among the recent ones.
    await press(back, 2);
    await until('image depuis le menu', () => !has(HomeLayer));
    await press(up);
    await until('zapping', () => playback.current?.name != 'Barres étalon');
    await until('chaîne suivante',
        () => playback.status == PlaybackStatus.playing);
    await leavePicture(tester, press);
    await until('récents', () => has(HomeLayer) && shows('Récents'));
    await press(down);
    expect(place().row, HomeRowKind.favourites);
    await press(ok);
    await until('favori ouvert', () => plays('Barres étalon'));
    // It opened its group: the arrows do not stay among the favourites.
    await press(up);
    await until('zapping après un favori',
        () => playback.current?.name != 'Barres étalon');
    await leavePicture(tester, press);
    await until('accueil encore', () => has(HomeLayer));

    // The titles: to the page of one, and back on the same tile.
    await press(down, 3);
    expect(place().row, HomeRowKind.films);
    await press(right, 2);
    await tester.pump(const Duration(milliseconds: 600));
    await capture(tester, '43-accueil-films');
    await press(ok);
    await until('fiche du film', () => shows('Regarder'));
    await press(back);
    await until('retour sur la vignette', () => has(HomeLayer));
    expect(place().row, HomeRowKind.films);
    expect(place().tiles[HomeRowKind.films], 2);
    await press(LogicalKeyboardKey.keyM);
    await until('options du titre', () => shows('Ouvrir la fiche'));
    await capture(tester, '44-accueil-options');
    await press(back);
    await press(down);
    expect(place().row, HomeRowKind.series);
    await press(right);
    await capture(tester, '45-accueil-series');
    // Around both ends.
    await press(down);
    expect(place().row, isNull);
    await press(up);
    expect(place().row, HomeRowKind.series);
    await press(back);
    expect(place().row, isNull);

    // The menu, and the grid of the programmes on its own line.
    await press(left);
    await capture(tester, '46-accueil-menu');
    await press(down, 2);
    await press(ok);
    await until('programme', () => has(GuideLayer));
    await capture(tester, '47-programme');
    await press(LogicalKeyboardKey.keyH);
    await until('touche H', () => has(HomeLayer));

    // Stopped: the channel is offered.
    await press(LogicalKeyboardKey.mediaStop);
    await until('chaîne proposée', () => shows('Dernière chaîne regardée'));
    await capture(tester, '48-accueil-arret');
    final last = library().lastChannel!.name;

    // Opened again: the channel plays at the top of the home page.
    await launch();
    await until('reprise en haut', () => plays(last) && has(HomeLayer));
    expect(shows('Grand écran'), isTrue);

    // Not resumed when the person does not want it.
    library().choose(Setting.resumeLast, 0);
    await tester.pump(const Duration(milliseconds: 300));
    await playback.stop();
    await launch();
    await until('sans reprise', () => shows('Dernière chaîne regardée'));
    await tester.pump(const Duration(seconds: 1));
    expect(playback.status, PlaybackStatus.idle);
    await press(ok);
    await until('dernière chaîne', () => plays(last) && !has(HomeLayer));

    // The mouse.
    await leavePicture(tester, press);
    await until('accueil à la souris', () => has(HomeLayer));
    final next = find.byTooltip('Après : Derniers films ajoutés');
    await tester.ensureVisible(next);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(next);
    await tester.pump(const Duration(milliseconds: 600));
    await capture(tester, '49-accueil-souris');
    await tester.tap(find.text('Trame de nuit').last, warnIfMissed: false);
    await until('fiche à la souris', () => shows('Regarder'));
    await press(back);
    await until('accueil après la fiche', () => has(HomeLayer));

    await playback.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });
}
