// Needs the local server: node scripts/faux-serveur.mjs
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/shelf.dart';
import 'package:alpha/core/settings.dart';
import 'package:alpha/core/sources/catchup_url.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/layers/channels_layer.dart';
import 'package:alpha/ui/layers/guide_layer.dart';
import 'package:alpha/ui/layers/history_layer.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/layers/reminders_layer.dart';
import 'package:alpha/ui/layers/search_layer.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/stage_page.dart';
import 'package:alpha/ui/widgets/episode_tile.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'bar.dart';
import 'access_journey.dart';
import 'account_journey.dart';
import 'home_journey.dart';
import 'phone_journey.dart';
import 'profiles_journey.dart';
import 'signed_in.dart';
import 'two_sources_journey.dart';

const captures = String.fromEnvironment('CAPTURES');

/// Asks the local server to refuse the channels for some time.
Future<void> _refuse({required int seconds}) async {
  final client = HttpClient();
  final request = await client.getUrl(
    Uri.parse('http://127.0.0.1:8090/essai/refuser?secondes=$seconds'),
  );
  await (await request.close()).drain<void>();
  client.close();
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Another window may come to the front during the test: keep the keys here.
  SystemChannels.lifecycle.setMessageHandler((_) async => null);
  ui.PlatformDispatcher.instance.onViewFocusChange = (_) {};

  testWidgets('from the first source to replay', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-essai');
    addTearDown(() => folder.deleteSync(recursive: true));
    await signIn(folder, 'parcours@exemple.fr');
    final playback = Playback();
    await tester.pumpWidget(AlphaApp(
      store: SettingsStore(folder, WindowsSecretBox()),
      playback: playback,
      site: Uri.parse('http://127.0.0.1:8096'),
    ));
    final library = tester.widget<StagePage>(find.byType(StagePage)).library;

    bool shows(String text) => find.text(text).evaluate().isNotEmpty;

    Future<void> until(
      String what,
      bool Function() done, {
      int seconds = 10,
    }) async {
      final watch = Stopwatch()..start();
      while (!done()) {
        if (watch.elapsed.inSeconds > seconds) {
          final texts = find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .nonNulls
              .join(' | ');
          fail('Not reached: $what\nplayback ${playback.status}, '
              'replay ${playback.replay?.title}, '
              'channel ${playback.current?.name}\n'
              'focus ${FocusManager.instance.primaryFocus}, '
              'window ${tester.binding.lifecycleState}\nOn screen: $texts');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      debugPrint('ESSAI $what : ${watch.elapsedMilliseconds} ms');
    }

    Future<void> rest([int milliseconds = 250]) async {
      for (var i = 0; i < milliseconds; i += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> capture(String name) => _capture(tester, name);

    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await rest();
    }

    Future<void> hold(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(key);
      await rest(100);
      await tester.sendKeyRepeatEvent(key);
      await tester.sendKeyRepeatEvent(key);
      await rest(200);
      await tester.sendKeyUpEvent(key);
      await rest();
    }

    bool playing(String name) =>
        playback.current?.name == name &&
        playback.status == PlaybackStatus.playing;

    await until('accueil', () => shows('Ajouter une source'));
    await capture('1-accueil');
    await tester.tap(find.text('Ajouter une source'));
    await until('formulaire',
        () => find.byType(TextFormField).evaluate().length == 5);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Essai');
    await tester.enterText(fields.at(1), '127.0.0.1:8090');
    await tester.enterText(fields.at(2), 'demo');
    await tester.enterText(fields.at(3), 'faux');
    await tester.tap(find.text('Ajouter'));
    await until('mauvais mot de passe refusé',
        () => shows('Identifiant ou mot de passe refusé.'));
    // The click on the button took the focus away: click the field first.
    await tester.tap(fields.at(3));
    await rest(200);
    await tester.enterText(fields.at(3), 'demo');
    await tester.tap(find.text('Ajouter'));
    await until('chaînes', () => library.visible.isNotEmpty);
    await until('guide', () => library.guideStatus == GuideStatus.ready);
    await rest();

    library.choose(Setting.recentAfter, 0);

    // From here, the keyboard alone, as with a remote control.
    bool has(Type layer) => find.byType(layer).evaluate().isNotEmpty;
    Future<void> openGuide(String what) async {
      await until('accueil, $what', () => has(HomeLayer));
      await press(LogicalKeyboardKey.keyG);
      await until(what, () => has(GuideLayer));
    }

    await openGuide('guide ouvert');
    await press(LogicalKeyboardKey.enter);
    await until('aperçu dans le guide',
        () => playing('Mire couleur') && has(GuideLayer));
    await capture('2-guide');
    await press(LogicalKeyboardKey.enter);
    await until('plein cadre', () => !has(GuideLayer));
    await capture('3-infos');
    await press(LogicalKeyboardKey.arrowUp);
    await until('chaîne suivante', () => playing('Barres étalon'));
    await press(LogicalKeyboardKey.arrowRight);
    await until('chaîne précédente', () => playing('Mire couleur'));
    await press(LogicalKeyboardKey.pageUp);
    await until('chaîne suivante', () => playing('Barres étalon'));
    await press(LogicalKeyboardKey.arrowDown);
    await until('chaîne d’avant', () => playing('Mire couleur'));
    await press(LogicalKeyboardKey.digit2);
    await until('chaîne 2', () => playing('Barres étalon'));
    await press(LogicalKeyboardKey.digit1);
    await until('chaîne 1', () => playing('Mire couleur'));

    // Back hides the bar first, then leads to the home page.
    await press(LogicalKeyboardKey.keyI);
    expect(barShows(tester), isTrue);
    await capture('3-barre');
    await press(LogicalKeyboardKey.escape);
    expect(barShows(tester), isFalse);
    expect(has(HomeLayer), isFalse);
    expect(playing('Mire couleur'), isTrue);
    await capture('3-barre-masquee');
    await press(LogicalKeyboardKey.escape);
    await until('accueil après la barre', () => has(HomeLayer));
    await press(LogicalKeyboardKey.enter);
    await until('image après la barre', () => !has(HomeLayer));
    // The bar was there before the band: it does not stay under it.
    await press(LogicalKeyboardKey.keyI);
    await press(LogicalKeyboardKey.enter);
    await until('bandeau par-dessus la barre', () => shows('Récentes'));
    await press(LogicalKeyboardKey.escape);
    expect(barShows(tester), isFalse);
    expect(has(HomeLayer), isFalse);
    // Paused, the bar stays: Back is not a key for nothing.
    await press(LogicalKeyboardKey.space);
    expect(playback.paused, isTrue);
    await press(LogicalKeyboardKey.escape);
    await until('accueil en pause', () => has(HomeLayer));
    await press(LogicalKeyboardKey.enter);
    await until('image en pause', () => !has(HomeLayer));
    await press(LogicalKeyboardKey.space);
    await until('lecture reprise', () => playing('Mire couleur'));

    // Down, held: the search, over the channel that goes on.
    Future<void> holdDown(String what) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowDown);
      await rest(100);
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowDown);
        await rest(50);
      }
      await until('recherche par appui long, $what', () => has(SearchLayer));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowDown);
      await rest();
    }

    await holdDown('direct');
    expect(playing('Mire couleur'), isTrue);
    await tester.enterText(find.byType(TextField), 'a');
    await rest(1500);
    await capture('12-recherche-transparente');
    expect(playing('Mire couleur'), isTrue);
    await press(LogicalKeyboardKey.escape);
    await until('recherche refermée', () => !has(SearchLayer));
    expect(has(HomeLayer), isFalse);
    expect(playing('Mire couleur'), isTrue);

    // OK: the channels. Then Up: play, and the bar.
    await press(LogicalKeyboardKey.enter);
    await until('chaînes récentes', () => shows('Récentes'));
    expect(shows('Pause'), isFalse);
    await capture('4-recentes');
    await press(LogicalKeyboardKey.arrowUp);
    await until('commandes de lecture', () => shows('Pause'));
    await capture('4-lecture');
    await press(LogicalKeyboardKey.enter);
    expect(playback.paused, isTrue);
    expect(shows('Lecture'), isTrue);
    await press(LogicalKeyboardKey.enter);
    expect(playback.paused, isFalse);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowLeft);
    await until('recul pendant le direct',
        () => playback.replay != null && playing('Mire couleur'));
    expect(shows('En différé'), isTrue);
    await capture('4-differe');
    await tester.tap(find.byTooltip('Revenir au direct'));
    await until('retour au direct',
        () => playback.replay == null && playing('Mire couleur'));
    // Down from the bar: play, the channels, then the options alone.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await until('options seules',
        () => shows('Décalage son') && !shows('Récentes'));
    await press(LogicalKeyboardKey.arrowUp);
    // Without a favourite, the recent channels, after the icon.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter);
    await until('chaîne récente', () => playing('Barres étalon'));
    await hold(LogicalKeyboardKey.enter);
    await until('menu rapide', () => shows('Décalage son'));
    await capture('5-menu-rapide');
    await press(LogicalKeyboardKey.escape);
    expect(playback.audioTracks, hasLength(1));
    await press(LogicalKeyboardKey.arrowRight);
    await until('retour', () => playing('Mire couleur'));

    await press(LogicalKeyboardKey.arrowLeft);
    await until('volet', () => has(ChannelsLayer));
    await press(LogicalKeyboardKey.keyF);
    expect(library.isFavourite(library.visible.first), isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    await capture('6-chaines');
    await press(LogicalKeyboardKey.arrowRight);
    // The white logo stays readable on the light row.
    await press(LogicalKeyboardKey.arrowDown);
    await capture('6-logo-blanc');
    await press(LogicalKeyboardKey.arrowUp);
    expect(shows('Pas de programme annoncé.'), isFalse);
    await capture('6-programmes');

    // Right: the programmes of the channel, then the days.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowUp);
    await until('programme passé du volet', () => shows('À revoir'));
    await capture('6-programme-passe');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowUp);
    await capture('6-jours');
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.enter);
    await until('programme de la veille',
        () => playback.replay != null && playing('Mire couleur'));
    expect(
      DateTime.now().toUtc().difference(playback.replay!.start).inHours,
      inInclusiveRange(1, 71),
    );
    expect(has(ChannelsLayer), isFalse);
    await playback.backToLive();
    await until('direct après la veille',
        () => playback.replay == null && playing('Mire couleur'));

    // The band: the favourites, the recent channels when asked for, and back.
    // The last one watched comes first, wherever it is in the lists.
    final others = library.visible.skip(1).toList()
      ..forEach(library.toggleFavourite);
    await playback.open(others.first);
    await until('autre favori', () => playing('Barres étalon'));
    library.rememberLast(others.first);
    await playback.open(library.visible.first);
    await until('premier favori', () => playing('Mire couleur'));
    library.rememberLast(library.visible.first);
    expect(
      [for (final c in library.favouritesByUse.take(2)) c.name],
      ['Mire couleur', 'Barres étalon'],
    );
    await press(LogicalKeyboardKey.enter);
    await until('favoris du bandeau',
        () => shows('Récentes') && !shows('Effacer'));
    await capture('4-favoris');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await capture('4-logo-blanc');
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    others.forEach(library.toggleFavourite);
    await until('un seul favori', () => !shows('Jardin fractal'));
    await press(LogicalKeyboardKey.enter);
    await until('récentes du bandeau',
        () => shows('Effacer') && shows('Barres étalon'));
    await capture('4-favoris-recentes');
    await press(LogicalKeyboardKey.enter);
    await until('favoris de nouveau', () => !shows('Effacer'));
    // Around: from the icon to the last favourite, the channel on. Chosen
    // there, it is not followed by the other favourites, but by its group.
    library.show(Shelf.favourites);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.enter);
    await until('bandeau refermé', () => !shows('Récentes'));
    expect(playback.current, library.visible.first);
    expect(library.shelf, Shelf.group(library.visible.first.group));
    await press(LogicalKeyboardKey.arrowUp);
    await until('voisine du groupe', () => playing('Barres étalon'));
    await press(LogicalKeyboardKey.arrowDown);
    await until('retour au favori', () => playing('Mire couleur'));
    library.show(Shelf.all);

    // The last favourite gone, its place says how to have one.
    library.toggleFavourite(library.visible.first);
    await press(LogicalKeyboardKey.enter);
    await until('récentes sans favori', () => shows('Effacer'));
    await press(LogicalKeyboardKey.enter);
    await until('invitation', () => shows('Aucun favori'));
    await capture('4-sans-favori');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter);
    expect(library.isFavourite(library.visible.first), isTrue);
    await until('favori ajouté', () => !shows('Aucun favori'));
    await press(LogicalKeyboardKey.escape);
    await until('bandeau fermé', () => !shows('Récentes'));

    // Another server, another address: found alone.
    final other = library.visible[1];
    final now = DateTime.now().toUtc();
    final past = library.guide.of(other).firstWhere(
        (p) => p.stop.isBefore(now) && canReplay(other.channel, p, now));
    await playback.open(other, replay: past);
    await until('replay par l’autre adresse',
        () => playback.replay != null && playing('Barres étalon'));
    await playback.open(library.visible.first);
    await until('retour à la première', () => playing('Mire couleur'));

    // The server refuses for a while: the channel comes back by itself.
    await _refuse(seconds: 7);
    await press(LogicalKeyboardKey.arrowUp);
    await until('refus signalé', () => shows('Cette chaîne ne répond pas'));
    expect(shows('Le serveur refuse l’accès (403)'), isTrue);
    await rest();
    await capture('6-refus');
    await until('reprise toute seule', () => playing('Barres étalon'),
        seconds: 20);
    await _refuse(seconds: 2);
    await press(LogicalKeyboardKey.arrowDown);
    await until('refus bref, sans message', () {
      expect(shows('Cette chaîne ne répond pas'), isFalse);
      return playing('Mire couleur');
    });

    // OK on "try again", sooner than the next call of its own.
    await _refuse(seconds: 7);
    await press(LogicalKeyboardKey.arrowUp);
    await until('second refus signalé',
        () => shows('Cette chaîne ne répond pas'));
    await press(LogicalKeyboardKey.enter);
    await until('réessayer par OK', () => playing('Barres étalon'),
        seconds: 4);
    expect(shows('Récentes'), isFalse);
    await press(LogicalKeyboardKey.arrowDown);
    await until('retour à la mire', () => playing('Mire couleur'));

    await press(LogicalKeyboardKey.arrowLeft);
    await until('volet rouvert', () => has(ChannelsLayer));
    await hold(LogicalKeyboardKey.enter);
    await until('options', () => shows('Retirer des favoris'));
    await capture('7-options');
    await press(LogicalKeyboardKey.escape);
    await until('options fermées', () => !shows('Retirer des favoris'));
    for (var i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    await until('panne signalée', () => shows('Cette chaîne ne répond pas'));
    await press(LogicalKeyboardKey.arrowRight);
    await until('lecture après une panne', () => playing('Mire couleur'));

    await leavePicture(tester, press);
    await openGuide('retour au guide');
    await press(LogicalKeyboardKey.arrowLeft);
    await until('groupes', () => shows('Récentes'));
    await capture('8-guide-groupes');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    expect(library.visible, hasLength(2));
    for (var i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    expect(library.visible, hasLength(4));
    await press(LogicalKeyboardKey.arrowLeft);
    await capture('9-guide-menu');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await hold(LogicalKeyboardKey.arrowLeft);
    await until('programme à revoir', () => shows('À revoir'));
    await press(LogicalKeyboardKey.enter);
    await until('replay',
        () => playback.replay != null && playing('Mire couleur'));

    // The arrows do what they do live, and the replay goes on.
    await press(LogicalKeyboardKey.arrowLeft);
    await until('volet pendant le replay', () => has(ChannelsLayer));
    // It opens on what is being watched, and says so.
    await until('repère du replay', () => shows('En cours de lecture'));
    await capture('10-replay-volet');
    await press(LogicalKeyboardKey.arrowRight);
    await capture('10-replay-programmes');
    await press(LogicalKeyboardKey.arrowUp);
    await until('programmes pendant le replay', () => shows('À revoir'));
    await press(LogicalKeyboardKey.arrowDown);
    // OK on it closes the panel, and the replay goes on.
    await press(LogicalKeyboardKey.enter);
    await until('volet refermé', () => !has(ChannelsLayer));
    await holdDown('replay');
    expect(playback.replay, isNotNull);
    expect(playback.status, PlaybackStatus.playing);
    await press(LogicalKeyboardKey.escape);
    await until('replay après la recherche', () => !has(SearchLayer));
    expect(playback.replay, isNotNull);
    expect(playback.replay, isNotNull);
    expect(playback.position.value.inSeconds, lessThan(60));

    // Moving is for the bar of the band.
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await until('avance demandée',
        () => playback.status == PlaybackStatus.opening);
    await until('avance de deux minutes',
        () => playback.position.value.inSeconds > 120 && playing('Mire couleur'));
    await capture('10-replay');
    await press(LogicalKeyboardKey.escape);

    // In the guide too: marked, and OK on the present leads back to live.
    await press(LogicalKeyboardKey.escape);
    await openGuide('guide pendant le replay');
    await hold(LogicalKeyboardKey.arrowLeft);
    await until('repère du replay dans le guide',
        () => shows('En cours de lecture'));
    await capture('10-replay-guide');
    bool present() => find.textContaining('encore ').evaluate().isNotEmpty;
    for (var i = 0; i < 4 && !present(); i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    await press(LogicalKeyboardKey.enter);
    await until('direct depuis le guide',
        () => playback.replay == null && playing('Mire couleur'));
    // First beside the guide, then on the whole window.
    if (has(GuideLayer)) await press(LogicalKeyboardKey.enter);
    await until('image seule', () => !has(GuideLayer));

    await leavePicture(tester, press);
    await openGuide('guide rouvert');
    await press(LogicalKeyboardKey.arrowRight);
    await until('programme à venir', () => shows('À venir'));
    await press(LogicalKeyboardKey.enter);
    await until('menu du programme', () => shows('Me le rappeler'));
    expect(shows('Enregistrer'), isFalse);
    await press(LogicalKeyboardKey.enter);
    await capture('11-programmation');

    await press(LogicalKeyboardKey.keyR);
    await until('recherche', () => has(SearchLayer));
    await tester.enterText(find.byType(TextField), 'pixels');
    await until('programmes trouvés',
        () => find.text('Atelier des pixels').evaluate().length > 2);
    await press(LogicalKeyboardKey.arrowDown);
    await capture('12-recherche');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.escape);
    await until('recherche fermée', () => !has(SearchLayer));

    // The home page, the main menu, then the video again.
    for (var i = 0; i < 2; i++) {
      await press(LogicalKeyboardKey.escape);
    }
    for (var i = 0; i < 8; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    await until('réglages', () => shows('Sources et chaînes'));
    expect(shows('Mon compte') && !shows('Non connecté'), isTrue);
    for (var i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    await until('réglages du guide', () => shows('Hauteur des lignes'));
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(library.settings[Setting.numbers], Setting.sourceNumbers);
    await capture('13-reglages');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('réglages des récentes',
        () => shows('Ajout aux récentes') && shows('Après 24 h'));
    await capture('13-reglages-recentes');
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.escape);
    await until('réglages fermés', () => !shows('Sources et chaînes'));

    for (var i = 0; i < 5; i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    await press(LogicalKeyboardKey.enter);
    await until('films', () => shows('La Mire et le Phare'));
    await press(LogicalKeyboardKey.arrowRight);
    await rest(800);
    await capture('15-films');
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.keyF);
    await press(LogicalKeyboardKey.enter);
    await until('fiche du film', () => shows('Regarder'));
    await until('détails du film',
        () => find.textContaining('de Personne').evaluate().isNotEmpty);
    await capture('16-film');
    bool video() =>
        playback.feature != null && playback.status == PlaybackStatus.playing;
    await press(LogicalKeyboardKey.enter);
    await until('lecture du film', video);
    await holdDown('film');
    expect(video(), isTrue);
    await press(LogicalKeyboardKey.escape);
    await until('film après la recherche', () => !has(SearchLayer));
    expect(video(), isTrue);
    expect(playback.length.inMinutes, 10);
    await press(LogicalKeyboardKey.arrowRight);
    await until('avance de 30 secondes',
        () => playback.position.value.inSeconds > 30);
    await rest(1200);
    await capture('17-film-lecture');
    expect(barShows(tester), isTrue);
    await press(LogicalKeyboardKey.escape);
    expect(barShows(tester), isFalse);
    expect(video(), isTrue);
    await press(LogicalKeyboardKey.escape);
    await until('reprise proposée',
        () => find.textContaining('Reprendre à 00:3').evaluate().isNotEmpty);
    await press(LogicalKeyboardKey.enter);
    await until('reprise du film',
        () => video() && playback.position.value.inSeconds >= 31);
    // The page, the wall, the groups, the menu, then the home page.
    await leavePicture(tester, press);
    for (var i = 0; i < 4; i++) {
      await press(LogicalKeyboardKey.escape);
    }
    await until('retour à l’accueil depuis les films', () => has(HomeLayer));

    await press(LogicalKeyboardKey.arrowLeft);
    for (var i = 0; i < 4; i++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    await press(LogicalKeyboardKey.enter);
    await until('séries', () => shows('Régie finale'));
    await press(LogicalKeyboardKey.enter);
    await until('épisodes', () => shows('3. Prise 3'));

    int? litEpisode() => tester
        .widgetList<EpisodeTile>(find.byType(EpisodeTile))
        .where((tile) => tile.lit)
        .firstOrNull
        ?.episode
        .number;
    // From the buttons, then along the grid.
    Future<void> toEpisode(int number) async {
      for (var i = 0; i < 9 && litEpisode() != number; i++) {
        await press(LogicalKeyboardKey.arrowRight);
      }
      expect(litEpisode(), number);
    }

    await toEpisode(2);
    await capture('18-serie');
    await press(LogicalKeyboardKey.enter);
    await until('lecture de l’épisode 2',
        () => video() && playback.feature?.episode?.number == 2);
    await press(LogicalKeyboardKey.enter);
    await until('épisode suivant proposé',
        () => find.byTooltip('Épisode suivant').evaluate().isNotEmpty);
    await capture('19-serie-lecture');
    await tester.tap(find.byTooltip('Épisode suivant'));
    await until('lecture de l’épisode 3',
        () => video() && playback.feature?.episode?.number == 3);
    // Long enough to count as watched.
    await press(LogicalKeyboardKey.arrowRight);
    await until('avance dans l’épisode',
        () => playback.position.value.inSeconds > 25);
    await leavePicture(tester, press);
    await until('fiche de la série', () => find.textContaining('Saison 1/').evaluate().isNotEmpty);
    // Opened on the episode to go on with, and further down.
    await capture('18-serie-reprise');
    await toEpisode(7);
    await until('dernier épisode', () => shows('7. Prise 7'));
    await capture('18-serie-fin');
    // Around the end to the first, then up to the seasons.
    await press(LogicalKeyboardKey.arrowRight);
    await until('premier épisode', () => litEpisode() == 1);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    await until('liste des saisons', () => shows('Saison 2'));
    await capture('18-serie-saisons');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('saison sans vignette',
        () => shows('2. Prise 2') && !shows('3. Prise 3'));
    await capture('18-serie-sans-vignette');
    // The first season is marked as seen: the second one is next.
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    await toEpisode(2);
    await hold(LogicalKeyboardKey.enter);
    await until('options de l’épisode',
        () => shows('Marquer jusqu’ici comme vu'));
    await capture('18-serie-options');
    await tester.tap(find.text('Marquer la saison 1 comme vue'));
    await until('saison vue', () => shows('Regarder S2 É1'));
    await rest();
    await capture('18-serie-vue');
    for (var i = 0; i < 4; i++) {
      await press(LogicalKeyboardKey.escape);
    }
    await until('accueil après la série', () => has(HomeLayer));
    await press(LogicalKeyboardKey.enter);
    await until('retour aux chaînes', () => playing('Mire couleur'));
    await until('chaîne en plein cadre', () => !has(HomeLayer));

    // The mouse alone: the buttons come when it moves.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(300, 200));
    await mouse.moveTo(const Offset(320, 220));
    await rest();
    await capture('20-souris');
    await tester.tap(find.byTooltip('Pause'));
    await rest();
    expect(playback.paused, isTrue);
    await tester.tap(find.byTooltip('Lecture'));
    await tester.tap(find.byTooltip('Options'));
    await until('options à la souris', () => shows('Décalage son'));
    await press(LogicalKeyboardKey.escape);
    await mouse.moveTo(const Offset(340, 220));
    await rest();
    await tester.tap(find.byTooltip('Accueil'));
    await until('accueil à la souris', () => has(HomeLayer));
    await mouse.removePointer();
    await press(LogicalKeyboardKey.enter);
    await until('retour à la vidéo', () => !has(HomeLayer));

    await press(LogicalKeyboardKey.keyL);
    await until('page des rappels', () => has(RemindersLayer));
    await until('rappel gardé', () => shows('À venir'));
    await capture('14-rappels');
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    await until('historique', () => has(HistoryLayer) && shows('Aujourd’hui'));
    await until('film dans l’historique', () => shows('La Mire et le Phare'));
    await rest(800);
    await capture('22-historique');
    // From the last line, the film seen first, to its page and back.
    await press(LogicalKeyboardKey.pageDown);
    await press(LogicalKeyboardKey.enter);
    await until('fiche depuis l’historique',
        () => find.textContaining('de Personne').evaluate().isNotEmpty);
    await press(LogicalKeyboardKey.escape);
    await until('retour à l’historique', () => has(HistoryLayer));
    // The latest are the marks: their series opens on what comes next.
    await press(LogicalKeyboardKey.enter);
    await until('suite depuis l’historique', () => shows('Regarder S2 É1'));
    await press(LogicalKeyboardKey.escape);
    await until('retour des marques', () => has(HistoryLayer));
    // Then an episode watched: its series opens on it.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('épisode depuis l’historique', () => shows('3. Prise 3'));
    await capture('22-historique-episode');
    await press(LogicalKeyboardKey.escape);
    await until('historique encore', () => has(HistoryLayer));
    await press(LogicalKeyboardKey.arrowDown);
    await hold(LogicalKeyboardKey.enter);
    await until('options de l’historique',
        () => shows('Retirer de l’historique'));
    await capture('22-historique-options');
    await press(LogicalKeyboardKey.escape);

    // The groups of films, hidden and shown again.
    await press(LogicalKeyboardKey.arrowLeft);
    for (var i = 0; i < 3; i++) {
      await press(LogicalKeyboardKey.arrowUp);
    }
    await press(LogicalKeyboardKey.enter);
    await until('films encore', () => shows('Tout le catalogue'));
    await press(LogicalKeyboardKey.keyM);
    await until('options du film', () => shows('Gérer les groupes'));
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('groupes de films', () => shows('Groupes de films'));
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(library.hiddenGroups.where((g) => g.contains('/film:')),
        isNotEmpty);
    await capture('23-groupes-films');
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.enter);
    expect(library.hiddenGroups.where((g) => g.contains('/film:')), isEmpty);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.escape);
    await until('films affichés', () => !shows('Groupes de films'));
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('ma liste', () => shows('1 titre') && shows('La Mire et le Phare'));
    await capture('21-ma-liste');

    await playback.stop();
    await rest();
    await tester.pumpWidget(const SizedBox());
    await rest();
  });

  accessJourney(_capture);
  accountJourney(_capture);
  twoSourcesJourney(_capture);
  profilesJourney(_capture);
  homeJourney(_capture);
  phoneJourney(_capture);
}

Future<void> _capture(WidgetTester tester, String name) async {
  if (captures.isEmpty) return;
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  final view = tester.binding.renderViews.first;
  final image = await (view.debugLayer! as OffsetLayer).toImage(
    Offset.zero & (view.size * view.flutterView.devicePixelRatio),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$captures/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
}
