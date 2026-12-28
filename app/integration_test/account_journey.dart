import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/update/update_installer.dart';
import 'package:alpha/core/update/updater.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/layers/channel_wall.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/stage_page.dart';

import 'bar.dart';
import 'other_device.dart';

class _Installer implements UpdateInstaller {
  _Installer(this.folder);
  final Directory folder;
  int installs = 0;
  @override
  String get platform => 'windows';
  @override
  bool get byItself => true;

  @override
  bool get reopens => true;
  @override
  File get package => File('${folder.path}/mise-a-jour/paquet.zip');
  @override
  Future<void> prepare() async {}
  @override
  Future<bool> install() async {
    installs++;
    return false;
  }

  @override
  Future<void> clean() async {}
}

/// A published version, its package held back until [gate] opens.
Future<Updater> _published(_Installer installer, Completer<void> gate) async {
  final pair = await Ed25519().newKeyPair();
  final hash = await Sha256().hash(utf8.encode('neuf'));
  final fingerprint = [
    for (final byte in hash.bytes) byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  final payload = jsonEncode({
    'app': 'alpha',
    'platform': 'windows',
    'version': '0.3.0',
    'build': 3,
    'file': 'alpha-windows-0.3.0.zip',
    'size': 4,
    'sha256': fingerprint,
    'notes': ['Une nouveauté d’essai.', 'Une autre, un peu plus longue à lire.'],
  });
  final signature = await Ed25519().sign(utf8.encode(payload), keyPair: pair);
  return Updater(
    server: Uri.parse('http://essai.test'),
    version: '0.2.0',
    build: 2,
    installer: installer,
    key: base64Url.encode((await pair.extractPublicKey()).bytes),
    client: MockClient.streaming((request, _) async {
      if (request.url.path.endsWith('.json')) {
        final sheet = jsonEncode({
          'payload': payload,
          'signature': base64Encode(signature.bytes),
        });
        return http.StreamedResponse(Stream.value(utf8.encode(sheet)), 200);
      }
      return http.StreamedResponse(() async* {
        yield utf8.encode('ne');
        await gate.future;
        yield utf8.encode('uf');
      }(), 200);
    }),
  );
}

/// A second device: nothing on it but the address and the password. The
/// account is made by scripts/essai.sh, with the fake Xtream source.
void accountJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('a new device gets everything from the account', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-compte');
    addTearDown(() => folder.deleteSync(recursive: true));
    final playback = Playback();
    final installer = _Installer(folder);
    final gate = Completer<void>();
    final updater = await _published(installer, gate);
    addTearDown(updater.dispose);
    await tester.pumpWidget(AlphaApp(
      key: UniqueKey(),
      store: SettingsStore(folder, WindowsSecretBox()),
      playback: playback,
      site: Uri.parse('http://127.0.0.1:8096'),
      updater: updater..start(),
    ));
    Future<void> until(String what, bool Function() reached) async {
      final clock = Stopwatch()..start();
      while (!reached()) {
        if (clock.elapsed > const Duration(seconds: 20)) {
          await capture(tester, '8-echec');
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
      debugPrint('ESSAI $what : ${clock.elapsedMilliseconds} ms');
    }

    Finder button(String text) => find.widgetWithText(FilledButton, text);
    bool shows(String text) => find.text(text).evaluate().isNotEmpty;

    await until('connexion', () => shows('Se connecter'));
    await tester.enterText(find.byType(TextFormField).at(1), 'tv@exemple.fr');
    await tester.enterText(find.byType(TextFormField).last, 'pas le bon');
    await tester.tap(button('Se connecter'));
    await until(
      'mot de passe refusé',
      () => shows('Adresse ou mot de passe incorrect.'),
    );
    await capture(tester, '8-connexion');
    // The click on the button took the focus away: click the field first.
    await tester.tap(find.byType(TextFormField).last);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextFormField).last, 'mot de passe tv');
    await tester.tap(button('Se connecter'));
    await until('compte ouvert',
        () => find.byType(StagePage).evaluate().isNotEmpty);
    final library = tester.widget<StagePage>(find.byType(StagePage)).library;
    await until('chaînes du compte', () => library.visible.isNotEmpty);
    expect(library.sources.single.name, 'Compte');
    expect(library.sources.single.id, 'web1');
    await until('favori du compte', () => library.preferences.favourites.isNotEmpty);
    // The new version shows by itself on the home page, and takes the keys.
    await until('mise à jour proposée à l’ouverture',
        () => shows('Alpha 0.3.0 est disponible'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 900));
    expect(updater.status, UpdateStatus.available);
    await capture(tester, '9-proposee');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until('plus tard', () => !shows('Alpha 0.3.0 est disponible'));
    await capture(tester, '8-accueil-compte');

    // Another device already plays from this source.
    final elsewhere = Directory.systemTemp.createTempSync('alpha-salon');
    addTearDown(() => elsewhere.deleteSync(recursive: true));
    final other = OtherDevice(elsewhere, Uri.parse('http://127.0.0.1:8096'));
    addTearDown(other.dispose);
    await other.signIn('tv@exemple.fr', 'mot de passe tv');
    other.play('web1', 'xtream:2', 'Barres étalon');
    await tester.pump(const Duration(seconds: 1));
    bool plays(String name) =>
        playback.status == PlaybackStatus.playing &&
        playback.current?.name == name;
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 300));
    }

    // Looking at the channels asks nothing, and does not take the picture.
    await tester.tap(find.byIcon(Icons.live_tv_rounded).first);
    await until('page TV', () => find.byType(ChannelWall).evaluate().isNotEmpty);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(shows('Lecture en cours sur Salon'), isFalse);
    expect(playback.status, PlaybackStatus.idle);
    await capture(tester, '8-tv-lecture-ailleurs');
    await press(LogicalKeyboardKey.keyG);
    await press(LogicalKeyboardKey.enter);
    await until('lecture en cours ailleurs',
        () => shows('Lecture en cours sur Salon'));
    await capture(tester, '8-lecture-ailleurs');
    expect(playback.status, PlaybackStatus.idle);
    await press(LogicalKeyboardKey.escape);
    await until('rien de changé', () => !shows('Lecture en cours sur Salon'));
    expect(other.stoppedBy, isNull);
    await press(LogicalKeyboardKey.enter);
    await until('question reposée', () => shows('Lecture en cours sur Salon'));
    expect(shows('Reprendre Barres étalon ici'), isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('lecture reprise ici', () => plays('Barres étalon'));
    expect(other.stoppedBy, isNotNull);

    // Then the other one takes it back, and this one again.
    await tester.runAsync(() => other.takeOver('web1', 'xtream:2', 'Barres étalon'));
    await until('lecture partie ailleurs',
        () => shows('La lecture continue sur Salon'));
    expect(playback.status, PlaybackStatus.idle);
    await capture(tester, '8-lecture-partie');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await until('lecture revenue', () => plays('Barres étalon'));

    // Left there, then another channel wanted here.
    await tester.runAsync(
      () => other.takeOver('web1', 'xtream:2', 'Barres étalon'),
    );
    await until('lecture repartie',
        () => shows('La lecture continue sur Salon'));
    await press(LogicalKeyboardKey.enter);
    await until('accueil sans lecture',
        () => find.byType(HomeLayer).evaluate().isNotEmpty);
    await press(LogicalKeyboardKey.keyG);
    await press(LogicalKeyboardKey.enter);
    await until('question pour une autre chaîne',
        () => shows('Regarder Mire couleur ici'));
    await press(LogicalKeyboardKey.enter);
    await until('autre chaîne ici', () => plays('Mire couleur'));

    // This device sent the names of its groups, for the page of the account.
    await until('groupes envoyés', () {
      unawaited(other.sync());
      final names = other.groups.parts;
      return ['live', 'film', 'series']
          .every((kind) => names['web1/$kind/0']?.isNotEmpty ?? false);
    });
    // A favourite chosen on the other device comes by itself, at once.
    final wanted = library.visible.firstWhere((c) => c.name == 'Jardin fractal');
    final clock = Stopwatch()..start();
    other.library.toggleFavourite(wanted);
    await until('favori venu de l’autre appareil', () => library.isFavourite(wanted));
    expect(clock.elapsed, lessThan(const Duration(seconds: 5)));
    await leavePicture(tester, press);
    await until('accueil après la reprise',
        () => find.byType(HomeLayer).evaluate().isNotEmpty);

    await until('version trouvée', () => updater.waiting);
    await tester.pump(const Duration(milliseconds: 500));
    expect(shows('Alpha 0.3.0 est disponible'), isFalse);
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await until(
      'version dans les réglages',
      () => shows('Version d’Alpha') && shows('0.3.0 disponible'),
    );
    await capture(tester, '9-reglages');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await until('réglages fermés', () => !shows('Version d’Alpha'));
    await tester.tap(find.byIcon(Icons.system_update_alt_rounded).first);
    await until(
      'nouveautés',
      () => shows('Alpha 0.3.0 est disponible') &&
          shows('•  Une nouveauté d’essai.'),
    );
    await capture(tester, '9-mise-a-jour');
    await tester.tap(button('Mettre à jour'));
    await until('téléchargement', () => shows('Téléchargement, 50 %'));
    await capture(tester, '9-telechargement');
    gate.complete();
    await until('installation demandée', () => installer.installs == 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));

    // Alpha opens while the other device plays: it asks by itself.
    other.play('web1', 'xtream:2', 'Barres étalon');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    final again = Playback();
    await tester.pumpWidget(AlphaApp(
      key: UniqueKey(),
      store: SettingsStore(folder, WindowsSecretBox()),
      playback: again,
      site: Uri.parse('http://127.0.0.1:8096'),
    ));
    await until('question à l’ouverture',
        () => shows('Lecture en cours sur Salon'));
    await tester.pump(const Duration(milliseconds: 300));
    await capture(tester, '8-ouverture');
    await tester.tap(find.text('Reprendre Barres étalon ici'));
    await until(
      'reprise à l’ouverture',
      () => again.status == PlaybackStatus.playing &&
          again.current?.name == 'Barres étalon',
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));
  });
}
