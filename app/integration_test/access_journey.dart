import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/core/models/source.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/core/sync/account_client.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/sign_in_page.dart';
import 'package:alpha/ui/stage_page.dart';

import 'signed_in.dart';

/// Without an account, Alpha shows and plays nothing. The keys alone.
void accessJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('closed without an account', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-ferme');
    addTearDown(() => folder.deleteSync(recursive: true));
    // Used before the account was required: its source is still there.
    await SettingsStore(folder, WindowsSecretBox()).saveSources(const [
      Source(
        id: 'a',
        name: 'Maison',
        kind: SourceKind.xtream,
        location: 'http://127.0.0.1:8090',
        username: 'demo',
        password: 'demo',
      ),
    ]);
    final playback = Playback();
    Future<void> launch() async {
      await tester.pumpWidget(const SizedBox());
      await playback.stop();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpWidget(AlphaApp(
        key: UniqueKey(),
        store: SettingsStore(folder, WindowsSecretBox()),
        playback: playback,
        site: accounts,
      ));
      await tester.pump(const Duration(milliseconds: 300));
    }

    bool shows(String text) => find.text(text).evaluate().isNotEmpty;
    bool has(Type type) => find.byType(type).evaluate().isNotEmpty;
    bool closed() => has(SignInPage) && !has(StagePage);
    bool plays() => playback.status == PlaybackStatus.playing;

    Future<void> until(String what, bool Function() done) async {
      final watch = Stopwatch()..start();
      while (!done()) {
        if (watch.elapsed.inSeconds > 30) {
          await capture(tester, '50-echec');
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

    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      for (var wait = 0; wait < 5; wait++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> type(String text) async {
      tester.testTextInput.enterText(text);
      await tester.pump(const Duration(milliseconds: 200));
    }

    /// The channel plays on the whole screen, from the home page.
    Future<void> watch() async {
      await until('accueil', () => has(HomeLayer));
      await press(LogicalKeyboardKey.keyG);
      await press(LogicalKeyboardKey.enter);
      await until('chaîne en lecture', plays);
    }

    // No key goes round the page.
    await launch();
    expect(closed(), isTrue);
    await capture(tester, '50-connexion');
    for (final key in [
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.browserHome,
      LogicalKeyboardKey.keyG,
      LogicalKeyboardKey.contextMenu,
      LogicalKeyboardKey.arrowUp,
    ]) {
      await press(key);
      expect(closed(), isTrue, reason: key.debugName);
    }
    expect(playback.status, PlaybackStatus.idle);

    await tester.enterText(
      find.byType(TextFormField).at(1),
      'ferme@exemple.fr',
    );
    await press(LogicalKeyboardKey.arrowDown);
    await type('pas le bon');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await until('refus', () => shows('Adresse ou mot de passe incorrect.'));
    expect(closed(), isTrue);
    await capture(tester, '50-refus');
    await press(LogicalKeyboardKey.arrowUp);
    await type(password);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    // What was on this device goes into the account.
    await watch();

    // Opened once, it works without the service.
    moveSite(folder, Uri.parse('http://127.0.0.1:8090'));
    await launch();
    expect(closed(), isFalse);
    await watch();

    // Taken away from the pages of the account while a channel plays.
    moveSite(folder, accounts);
    await launch();
    await watch();
    final token =
        SettingsStore(folder, WindowsSecretBox()).readAccount()!.token!;
    await tester.runAsync(() => AccountClient(accounts).signOut(token));
    await until('fermée à distance', closed);
    expect(plays(), isFalse);
    expect(shows('ferme@exemple.fr'), isTrue);
    await capture(tester, '51-deconnecte');
    // Closing it is not a way out.
    await launch();
    expect(closed(), isTrue);
    expect(shows('ferme@exemple.fr'), isTrue);

    // The address is known: the password alone is asked for.
    await type(password);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await watch();

    // Signed out from here.
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyH);
    await until('retour à l’accueil', () => has(HomeLayer));
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await until('réglages', () => shows('Mon compte'));
    // Once the panel has stopped sliding.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Mon compte'));
    await until('compte', () => shows('Se déconnecter'));
    await capture(tester, '52-compte');
    final open =
        SettingsStore(folder, WindowsSecretBox()).readAccount()!.token!;
    await tester.tap(find.text('Se déconnecter'));
    await until('déconnecté', closed);
    await until('compte fermé', () => !shows('Mon compte Alpha'));
    expect(plays(), isFalse);
    // The service was told before everything closed.
    await tester.runAsync(() => expectLater(
          AccountClient(accounts).items(open, 0),
          throwsA(isA<AccountException>()
              .having((e) => e.failure, 'failure', AccountFailure.expired)),
        ));
    await launch();
    expect(closed(), isTrue);

    // Signed in, but the account does not come: nothing is shown, no key
    // opens anything.
    await signIn(folder, 'ferme@exemple.fr');
    final silent = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final held = <Socket>[];
    silent.listen(held.add);
    moveSite(folder, Uri.parse('http://127.0.0.1:${silent.port}'));
    await launch();
    await until('attente', () => shows('Synchronisation de votre compte…'));
    await press(LogicalKeyboardKey.keyG);
    await press(LogicalKeyboardKey.enter);
    expect(shows('Synchronisation de votre compte…'), isTrue);
    expect(has(HomeLayer), isFalse);
    expect(playback.status, PlaybackStatus.idle);
    await capture(tester, '53-attente');
    for (final socket in held) {
      socket.destroy();
    }
    await silent.close();
    // The service is out of reach: what is already here can be watched.
    await watch();
    await playback.stop();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 200));
  });
}
