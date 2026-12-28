import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/layers/channel_row.dart';
import 'package:alpha/ui/layers/programmes_column.dart';
import 'package:alpha/ui/phone/phone_controls.dart';
import 'package:alpha/ui/widgets/episode_tile.dart';
import 'package:alpha/ui/phone/phone_home.dart';
import 'package:alpha/ui/phone/phone_picture.dart';
import 'package:alpha/ui/phone/phone_title_page.dart';
import 'package:alpha/ui/phone/phone_titles.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/sign_in_page.dart';
import 'package:alpha/ui/stage_page.dart';
import 'package:alpha/ui/widgets/poster.dart';

import 'signed_in.dart';

/// The interface of a phone, with fingers alone, in a window of its size.
void phoneJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('phone in the hand', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-telephone');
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
    await signIn(folder, 'telephone@exemple.fr');
    const standing = Size(392, 850);
    void hold(Size size) => tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    hold(standing);
    addTearDown(tester.view.reset);
    final playback = Playback();
    final nobody = Directory.systemTemp.createTempSync('alpha-personne');
    addTearDown(() => nobody.deleteSync(recursive: true));
    await tester.pumpWidget(AlphaApp(
      store: SettingsStore(nobody, box),
      playback: playback,
      site: accounts,
      touch: true,
    ));
    expect(find.byType(SignInPage), findsOneWidget);
    await capture(tester, '60-connexion-telephone');
    await tester.pumpWidget(AlphaApp(
      key: UniqueKey(),
      store: SettingsStore(folder, box),
      playback: playback,
      site: Uri.parse('http://127.0.0.1:8096'),
      touch: true,
    ));

    Library library() =>
        tester.widget<StagePage>(find.byType(StagePage)).library;
    bool shows(String text) => find.text(text).evaluate().isNotEmpty;
    bool has(Type page) => find.byType(page).evaluate().isNotEmpty;
    bool plays() => playback.status == PlaybackStatus.playing;
    bool full() =>
        tester.widget<PhonePicture>(find.byType(PhonePicture)).full;
    bool controls() =>
        tester.widget<PhoneControls>(find.byType(PhoneControls)).visible;

    Future<void> until(String what, bool Function() done) async {
      final watch = Stopwatch()..start();
      while (!done()) {
        if (watch.elapsed.inSeconds > 15) {
          final texts = find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .nonNulls
              .join(' | ');
          fail('Not reached: $what\nplayback ${playback.status}, '
              '${playback.current?.name}\nOn screen: $texts');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      debugPrint('ESSAI $what : ${watch.elapsedMilliseconds} ms');
    }

    Future<void> rest([int milliseconds = 450]) async {
      for (var i = 0; i < milliseconds; i += 50) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> tap(Finder what) async {
      await tester.tap(what.first);
      await rest();
    }

    Future<void> close() async {
      await tester.tapAt(const Offset(196, 60));
      await rest();
    }

    Finder picture() => find.byType(PhonePicture);

    /// For their whole time: they may be about to go. They also come by
    /// themselves when a picture starts, maybe between two taps.
    Future<void> showControls() async {
      final free = tester.getRect(picture()).center - const Offset(0, 55);
      for (var i = 0; i < 4; i++) {
        final hidden = !controls();
        await tester.tapAt(free);
        await rest(600);
        if (hidden && controls()) return;
      }
      fail('A tap does not show the controls');
    }

    await until('accueil', () => has(PhoneHome) && library().visible.isNotEmpty);
    await rest(1500);
    await capture(tester, '60-tel-accueil');

    // The channels, one of them under the picture.
    await tap(find.text('TV'));
    await until('chaînes', () => has(ChannelRow));
    await capture(tester, '61-tel-chaines-repos');
    await tap(find.byType(ChannelRow));
    await until('lecture', plays);
    await rest();
    expect(has(ChannelRow), isTrue);
    await capture(tester, '62-tel-chaines');

    // A swipe changes the channel, in the list too.
    final first = playback.current!.key;
    await tester.fling(picture(), const Offset(-160, 0), 900);
    await until('chaîne suivante', () => playback.current?.key != first);
    await until('lecture suivante', plays);
    await tester.fling(picture(), const Offset(160, 0), 900);
    await until('retour', () => playback.current?.key == first);
    await until('lecture retour', plays);

    // Long presses.
    await tester.longPress(find.byType(ChannelRow).first);
    await until('options', () => shows('Voir ses programmes'));
    await rest();
    await capture(tester, '63-tel-options');
    await tap(find.text('Voir ses programmes'));
    await until('ses programmes', () => has(ProgrammesColumn));
    await rest();
    await capture(tester, '64-tel-ses-programmes');
    await close();
    await tester.longPress(picture());
    await until('options de lecture', () => shows('Minuterie'));
    await rest();
    await capture(tester, '65-tel-lecture-options');
    await close();

    // The programmes, and one to watch again.
    await tap(find.text('Programme'));
    await until('programme', () => has(ProgrammesColumn));
    await rest();
    await capture(tester, '66-tel-programme');
    final column = tester
        .widget<ProgrammesColumn>(find.byType(ProgrammesColumn).first);
    final now = DateTime.now().toUtc();
    final past = library()
        .guide
        .of(column.item)
        .lastWhere((p) => p.stop.isBefore(now));
    column.onTap(past);
    await until('replay', () => playback.replay != null && plays());
    await rest(1500);
    final before = playback.position.value;
    final middle = tester.getRect(picture());
    final right = Offset(middle.right - 50, middle.center.dy - 40);
    await tester.tapAt(right);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(right);
    await rest(200);
    await capture(tester, '67-tel-avance');
    await until('avancé',
        () => playback.position.value - before > const Duration(seconds: 25));

    // On its side.
    hold(const Size(850, 392));
    await rest();
    expect(full(), isTrue);
    await showControls();
    await capture(tester, '68-tel-plein-ecran');
    await tap(find.byTooltip('Chaînes'));
    await until('liste', () => has(ChannelRow));
    await capture(tester, '69-tel-plein-ecran-chaines');
    await tester.tapAt(const Offset(100, 200));
    await rest();
    hold(standing);
    await rest();
    expect(full(), isFalse);

    // Films: nothing plays behind, and a film has its own page.
    await tap(find.text('Films'));
    await until('films', () => has(PosterTile));
    await until('silence', () => playback.status == PlaybackStatus.idle);
    await rest(1500);
    await capture(tester, '70-tel-films');
    await tester.longPress(find.byType(PosterTile).first);
    await until('options du film', () => shows('Gérer les groupes'));
    await rest();
    await capture(tester, '71-tel-film-options');
    await close();
    // Another one: here, the first does not get the end of its long press.
    await tap(find.byType(PosterTile).at(1));
    await until('fiche', () => has(PhoneTitlePage) && shows('Regarder'));
    await rest(1000);
    await capture(tester, '72-tel-fiche');
    await tap(find.text('Regarder'));
    await until('film', () => playback.feature != null && plays());
    await rest(800);
    await capture(tester, '73-tel-film');
    await showControls();
    await tap(find.byTooltip('Arrêter'));
    await until('fiche encore', () => has(PhoneTitlePage) && shows('Films'));

    // Series.
    await tap(find.text('Séries'));
    await until('séries', () => has(PosterTile) && has(PhoneTitles));
    await tap(find.byType(PosterTile));
    await until('fiche de série', () => find.textContaining('Saison 1/').evaluate().isNotEmpty);
    await rest(1000);
    await capture(tester, '74-tel-serie');
    await tester.drag(find.byType(PhoneTitlePage), const Offset(0, -500));
    await until('épisodes', () => has(EpisodeTile));
    await rest();
    await capture(tester, '75-tel-episodes');
    await tester.longPress(find.byType(EpisodeTile).first);
    await until('options de l’épisode', () => shows('Marquer comme vu'));
    await rest();
    await capture(tester, '75-tel-episode-options');
    await tap(find.text('Marquer comme vu'));
    await until('épisode vu',
        () => find.byIcon(Icons.check_rounded).evaluate().isNotEmpty);

    // Everything else.
    await tap(find.text('Plus'));
    await until('plus', () => shows('Réglages'));
    await rest();
    await capture(tester, '76-tel-plus');
    await tap(find.text('Réglages'));
    await until('réglages', () => shows('Sources et chaînes'));
    await rest();
    await capture(tester, '77-tel-reglages');
    await tap(find.text('Affichage'));
    await until('affichage', () => shows('Taille du texte'));
    await rest();
    await capture(tester, '78-tel-affichage');
    await close();
    await close();
    await tap(find.text('Plus'));
    await until('plus encore', () => shows('Historique'));
    await tap(find.text('Historique'));
    await rest(800);
    await capture(tester, '79-tel-historique');
    await tap(find.text('Accueil'));
    await until('accueil encore', () => has(PhoneHome));
    await tap(find.byTooltip('Rechercher'));
    await until('recherche', () => has(TextField));
    await tester.enterText(find.byType(TextField), 'la');
    await rest(1500);
    await capture(tester, '80-tel-recherche');
    expect(tester.takeException(), isNull);

    await playback.stop();
    await rest();
    await tester.pumpWidget(const SizedBox());
    await rest();
  });
}
