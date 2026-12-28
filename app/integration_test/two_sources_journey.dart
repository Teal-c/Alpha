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
import 'package:alpha/ui/layers/guide_grid.dart';
import 'package:alpha/ui/layers/guide_layer.dart';
import 'package:alpha/ui/layers/history_layer.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/layers/search_layer.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/stage_page.dart';

import 'signed_in.dart';

Source _source(String id, String name) => Source(
      id: id,
      name: name,
      kind: SourceKind.xtream,
      location: 'http://127.0.0.1:8090',
      username: 'demo',
      password: 'demo',
    );

/// Two subscriptions with the same names of groups, with the keys alone.
void twoSourcesJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('two sources stay apart', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-sources');
    addTearDown(() => folder.deleteSync(recursive: true));
    final store = SettingsStore(folder, WindowsSecretBox());
    await store.saveSources([_source('a', 'Maison'), _source('b', 'Chalet')]);
    await signIn(folder, 'sources@exemple.fr');
    final now = DateTime.now().millisecondsSinceEpoch;
    await store.saveWatching({
      'list': <String>[],
      'watched': [
        ['a/film:101', 'a/film:101', 200, 600, now, 'Bruit blanc'],
        ['b/film:101', 'b/film:101', 90, 600, now - 1000, 'Bruit blanc'],
      ],
    });
    final playback = Playback();
    await tester.pumpWidget(AlphaApp(
      key: UniqueKey(),
      store: store,
      playback: playback,
      site: Uri.parse('http://127.0.0.1:8096'),
    ));
    final library = tester.widget<StagePage>(find.byType(StagePage)).library;

    bool shows(String text) => find.text(text).evaluate().isNotEmpty;
    bool has(Type layer) => find.byType(layer).evaluate().isNotEmpty;
    int count(String text) => find.text(text).evaluate().length;

    Future<void> until(String what, bool Function() done) async {
      final watch = Stopwatch()..start();
      while (!done()) {
        if (watch.elapsed.inSeconds > 10) {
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
    const ok = LogicalKeyboardKey.enter;
    const back = LogicalKeyboardKey.escape;

    await until('deux sources', () => library.visible.length == 8);
    await until('accueil', () => has(HomeLayer));
    await press(LogicalKeyboardKey.keyG);
    await until('guide des deux sources', () => has(GuideLayer));

    // Favourites, all, recent, then the groups of each source.
    await press(left);
    await until('noms des sources', () => shows('Maison') && shows('Chalet'));
    expect(count('Mires'), 2);
    // Around the ends: the last group is above the first line.
    await press(up, 2);
    expect(library.shelf.group, (source: 'b', name: 'Expériences'));
    await capture(tester, '33-boucle-groupes');
    await press(down, 2);
    await press(down, 4);
    expect(library.shelf.group, (source: 'b', name: 'Mires'));
    expect([for (final c in library.visible) c.sourceId], ['b', 'b']);
    await capture(tester, '24-sources-guide');
    List<int?> numbers() =>
        [for (final c in library.visible) library.numberOf(c)];
    await press(down);
    expect(library.shelf.group, (source: 'b', name: 'Expériences'));
    expect(numbers(), [1, 2]);
    await capture(tester, '31-numeros-groupe');
    library.choose(Setting.numbers, Setting.sourceNumbers);
    expect(numbers(), [3, 4]);
    await capture(tester, '32-numeros-source');
    library.choose(Setting.numbers, Setting.placeNumbers);
    await press(up);

    // The channels of the guide too, but not with the arrow kept down.
    Future<void> isOn(LibraryChannel item) async {
      await press(LogicalKeyboardKey.keyF);
      expect(library.isFavourite(item), isTrue);
      await press(LogicalKeyboardKey.keyF);
      expect(library.isFavourite(item), isFalse);
    }

    await press(LogicalKeyboardKey.arrowRight);
    await isOn(library.visible.first);
    // The server announces slots twice: the chosen one must not be hidden.
    for (final row in tester.widgetList<GuideRow>(find.byType(GuideRow))) {
      for (final (i, p) in row.programmes.indexed.skip(1)) {
        expect(p.start.isBefore(row.programmes[i - 1].stop), isFalse);
      }
    }
    await capture(tester, '36-creneau-choisi');
    await press(up);
    await isOn(library.visible.last);
    await press(down);
    await isOn(library.visible.first);
    await tester.sendKeyDownEvent(down);
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyRepeatEvent(down);
    }
    await tester.sendKeyUpEvent(down);
    await isOn(library.visible.last);
    await press(down);
    await isOn(library.visible.first);
    await press(left);

    await press(LogicalKeyboardKey.keyM);
    await until('options du groupe', () => shows('Masquer ce groupe'));
    expect(shows('Mires, Chalet'), isTrue);
    await press(up);
    await press(down);
    await press(down, 3);
    await press(ok);
    expect(library.hiddenGroups, {'#b/live:Mires'});
    await until('un seul masqué', () => count('Mires') == 1);

    // Films, in the menu under the channels.
    await press(left);
    // Search, then around by the last line, and back down.
    await press(up, 4);
    await capture(tester, '34-boucle-menu');
    await press(down, 5);
    await press(ok);
    await until('films des deux sources',
        () => shows('Tout le catalogue') && count('Essais') == 2);
    await capture(tester, '25-sources-films');
    await press(up);
    await capture(tester, '35-boucle-films');
    await press(down);
    await press(LogicalKeyboardKey.keyM);
    await until('gérer', () => shows('Gérer les groupes'));
    await press(down, 2);
    await press(ok);
    // Two sources: which one first, and its groups alone.
    await until('choix de la source',
        () => shows('Groupes de films') && shows('Choisissez une source.'));
    await capture(tester, '26-sources-choix');
    await press(down);
    await press(ok);
    await until('groupes de Chalet', () => count('Tout masquer') == 1);
    await press(down);
    await press(ok);
    expect(library.hiddenGroups, {
      '#b/live:Mires',
      '#b/film:Longs réglages',
      '#b/film:Essais',
    });
    await capture(tester, '26-sources-groupes');
    await press(back, 3);
    await until('films de la première',
        () => !shows('Groupes de films') && count('Essais') == 1);

    // The menu again: series, my list, history.
    await press(left, 2);
    await press(down, 3);
    await press(ok);
    await until('historique', () => has(HistoryLayer));
    await until('sources dans l’historique',
        () =>
            find.textContaining(', Maison').evaluate().isNotEmpty &&
            find.textContaining(', Chalet').evaluate().isNotEmpty);
    await capture(tester, '27-sources-historique');

    await press(LogicalKeyboardKey.keyR);
    await until('recherche', () => has(SearchLayer));
    await tester.enterText(find.byType(TextField), 'barres');
    await until('source d’une chaîne', () => shows('Expériences, Chalet') || shows('Mires, Maison'));
    await capture(tester, '28-sources-recherche');
    await press(back, 2);

    // Another name for a source, from the settings.
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await until('réglages', () => shows('Sources et chaînes'));
    await press(down, 2);
    await press(ok);
    await until('lignes des sources',
        () => shows('Vos sources') && shows('Ajouter une source'));
    expect(shows('Maison') && shows('Chalet'), isTrue);
    expect(shows('Groupes de chaînes'), isFalse);
    await capture(tester, '29-sources-liste');
    // Each source has its own groups.
    await press(ok);
    await until('page de Maison', () => shows('Groupes affichés'));
    expect(find.textContaining('masqué').evaluate(), isEmpty);
    await press(back);
    await press(down);
    await press(ok);
    await until('page de Chalet', () => shows('Groupes affichés'));
    expect(shows('1 masqué') && shows('2 masqués'), isTrue);
    await capture(tester, '29-source-page');
    await press(ok);
    await until('chaînes de Chalet', () => count('Tout afficher') == 1);
    await capture(tester, '29-source-groupes');
    await press(ok);
    expect(library.hiddenGroups.any((g) => g.startsWith('#b/live:')), isFalse);
    await press(down, 2);
    await press(ok);
    expect(library.hiddenGroups.where((g) => g.contains('/live:')), hasLength(1));
    expect(library.hiddenGroups.every((g) => g.startsWith('#b/')), isTrue);
    await press(back);
    // Kept, when the answer is no.
    await press(down, 4);
    await press(ok);
    await until('retrait demandé', () => shows('Retirer Chalet ?'));
    await capture(tester, '29-source-retirer');
    await press(ok);
    await until('source gardée', () => !shows('Retirer Chalet ?'));
    expect(library.sources, hasLength(2));
    await press(ok);
    await until('page de Chalet encore', () => shows('Groupes affichés'));
    await press(down, 3);
    await press(ok);
    await until('formulaire rempli',
        () => shows('Modifier la source') && shows('Chalet'));
    await capture(tester, '30-source-modifier');
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(3), 'faux');
    await tester.tap(find.text('Enregistrer'));
    await until('mot de passe refusé',
        () => shows('Identifiant ou mot de passe refusé.'));
    expect(library.sources.last.password, 'demo');
    await tester.tap(fields.at(0));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(fields.at(0), 'Montagne');
    await tester.enterText(fields.at(3), 'demo');
    await tester.tap(find.text('Enregistrer'));
    await until('source renommée',
        () => !shows('Modifier la source') && shows('Montagne'));
    expect(library.sources.last.id, 'b');
    expect(library.hiddenGroups, contains('#b/film:Essais'));

    await playback.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 250));
  });
}
