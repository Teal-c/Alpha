import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:alpha/core/library.dart';
import 'package:alpha/core/storage/settings_store.dart';
import 'package:alpha/core/storage/windows_secret_box.dart';
import 'package:alpha/playback/playback.dart';
import 'package:alpha/ui/code_pad.dart';
import 'package:alpha/ui/layers/guide_layer.dart';
import 'package:alpha/ui/layers/home_layer.dart';
import 'package:alpha/ui/layers/reminders_layer.dart';
import 'package:alpha/ui/layers/search_layer.dart';
import 'package:alpha/ui/profiles_page.dart';
import 'package:alpha/ui/alpha_app.dart';
import 'package:alpha/ui/sign_in_page.dart';
import 'package:alpha/ui/stage_page.dart';

/// A child in the house, with a code to leave its profile, and the keys alone. The account is made by
/// scripts/essai.sh: two sources with the same names of groups.
void profilesJourney(Future<void> Function(WidgetTester, String) capture) {
  testWidgets('each profile has its own place', (tester) async {
    final folder = Directory.systemTemp.createTempSync('alpha-profils');
    addTearDown(() => folder.deleteSync(recursive: true));
    final playback = Playback();
    Future<void> launch() => tester.pumpWidget(AlphaApp(
          key: UniqueKey(),
          store: SettingsStore(folder, WindowsSecretBox()),
          playback: playback,
          site: Uri.parse('http://127.0.0.1:8096'),
        ));
    await launch();

    bool shows(String text) => find.text(text).evaluate().isNotEmpty;
    bool has(Type type) => find.byType(type).evaluate().isNotEmpty;
    bool locked() =>
        find.byIcon(Icons.lock_outline_rounded).evaluate().isNotEmpty;
    Library library() =>
        tester.widget<StagePage>(find.byType(StagePage)).library;

    Future<void> until(String what, bool Function() reached) async {
      final clock = Stopwatch()..start();
      while (!reached()) {
        if (clock.elapsed > const Duration(seconds: 20)) {
          await capture(tester, '9-echec');
          fail('Not reached: $what');
        }
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    Future<void> press(LogicalKeyboardKey key, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        await tester.pump(const Duration(milliseconds: 260));
      }
    }

    /// Goes down the open panel to the line, and presses OK.
    Future<void> choose(String label) async {
      await until(label, () => shows(label));
      for (var i = 0; i < 40; i++) {
        final line = find.ancestor(
          of: find.text(label).last,
          matching: find.byWidgetPredicate((w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color == const Color(0xFFECE9E4)),
        );
        if (line.evaluate().isNotEmpty) return press(LogicalKeyboardKey.enter);
        await press(LogicalKeyboardKey.arrowDown);
      }
      fail('Out of reach: $label');
    }

    /// Presses OK on the line until it says [value].
    Future<void> turn(String label, String value) async {
      await choose(label);
      for (var i = 0; i < 3 && !shows(value); i++) {
        await press(LogicalKeyboardKey.enter);
      }
      expect(shows(value), isTrue, reason: value);
    }

    Future<void> name(String value) async {
      await until('nom', () => has(TextField));
      await tester.enterText(find.byType(TextField), value);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(milliseconds: 400));
    }

    /// With the arrows, as on a remote without digits.
    Future<void> code(List<LogicalKeyboardKey> digits) async {
      await until('code', () => has(CodePad));
      for (final digit in digits) {
        await press(digit);
      }
      await tester.pump(const Duration(milliseconds: 300));
    }

    const right = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];

    await until('connexion', () => has(SignInPage));
    await tester.enterText(
      find.byType(TextFormField).at(1), 'profils@exemple.fr');
    await tester.enterText(find.byType(TextFormField).at(2), 'mot de passe tv');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await until('accueil', () => has(HomeLayer) && library().visible.length == 8);
    expect(shows('Changer de profil'), isFalse);

    // Two profiles more. No code is ever asked for.
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await choose('Profils');
    await choose('Ajouter un profil');
    await name('Léo');
    await until('premier créé', () => shows('Léo'));
    await tester.pump(const Duration(milliseconds: 20));
    await choose('Ajouter un profil');
    await name('Camille');
    await until('deuxième créé', () => shows('Camille'));
    await capture(tester, '9-reglages-profils');

    // One of them gets a code to leave, and shows the ticked groups alone.
    await choose('Léo');
    await until('son profil', () => shows('Mettre un code'));
    await turn('Afficher', 'Seulement les cochés');
    await choose('Mettre un code');
    await code(right);
    await until('deuxième saisie', () => shows('Retapez le code'));
    await capture(tester, '9-choisir-code');
    await code(right);
    await until('quand', () => shows('Quand le demander ?'));
    await capture(tester, '9-quand-le-demander');
    await choose('Pour sortir');
    await until('code mis', () => shows('Retirer le code'));
    await capture(tester, '9-un-profil');
    await press(LogicalKeyboardKey.escape);
    await until('liste des profils', () => shows('Ouvrir un autre profil'));
    await choose('Ouvrir un autre profil');
    await until('choix', () => has(ProfilesPage));
    await capture(tester, '9-qui-regarde');

    // It opens without the code: nothing at first, the groups behind it.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter);
    await until('rien à regarder', () => shows('Choisir les groupes'));
    expect(library().shown, isEmpty);
    await capture(tester, '9-enfant-vide');
    await press(LogicalKeyboardKey.keyL);
    await press(LogicalKeyboardKey.keyG);
    expect(has(RemindersLayer) || has(GuideLayer), isFalse);
    await press(LogicalKeyboardKey.keyH);
    expect(has(HomeLayer), isFalse);
    await press(LogicalKeyboardKey.enter);
    await code(List.filled(4, LogicalKeyboardKey.digit0));
    expect(shows('Ce n’est pas ce code.'), isTrue);
    await capture(tester, '9-code-faux');
    // One, two, three and four with the arrows.
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    await choose('Chaînes');
    await until('groupes', () => shows('Mires'));
    await choose('Expériences');
    await capture(tester, '9-groupes-autorises');
    await press(LogicalKeyboardKey.escape, 2);
    await until('accueil de l’enfant', () => has(HomeLayer));
    // No group of films is ticked.
    await tester.pump(const Duration(seconds: 1));
    expect(shows('Derniers films ajoutés'), isFalse);
    // The group of that name in the second source is the one chosen.
    expect(library().shown, hasLength(2));
    expect({for (final c in library().shown) c.group.name}, {'Expériences'});
    expect({for (final c in library().shown) c.sourceId}, hasLength(1));
    await capture(tester, '9-accueil-enfant');
    expect(shows('Mires'), isFalse);

    // No way around: search, reminders, settings.
    await press(LogicalKeyboardKey.keyR);
    await until('recherche', () => has(SearchLayer));
    await tester.enterText(find.byType(TextField).first, 'mire');
    await tester.pump(const Duration(milliseconds: 600));
    await capture(tester, '9-recherche-enfant');
    expect(shows('Mire couleur'), isFalse);
    await press(LogicalKeyboardKey.escape);
    await press(LogicalKeyboardKey.keyL);
    expect(has(RemindersLayer), isFalse);
    await press(LogicalKeyboardKey.keyG);
    await until('guide', () => has(GuideLayer));
    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await until('code des réglages', () => has(CodePad));
    await press(LogicalKeyboardKey.escape);
    expect(shows('Sources et chaînes'), isFalse);
    await playback.open(library().visible.first);
    await until('lecture de l’enfant',
        () => playback.status == PlaybackStatus.playing);

    // The code to leave, then no other to open the first profile.
    await tester.tap(find.byIcon(Icons.switch_account_outlined).first);
    await code(List.filled(4, LogicalKeyboardKey.digit0));
    expect(has(ProfilesPage), isFalse);
    await capture(tester, '9-code-sortir');
    await code(right);
    await until('choix à nouveau', () => has(ProfilesPage));
    expect(playback.status, PlaybackStatus.idle);
    expect(locked(), isFalse);

    // Hidden or closed there, before another one opens: locked again.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await until('verrou au retour', () => locked());
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
    await launch();
    await until('choix verrouillé', () => has(ProfilesPage));
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.enter);
    await code(right);
    await until('profil principal',
        () => has(StagePage) && library().visible.length == 8);
    expect(library().favourites, hasLength(1));

    // Alpha opened again: who watches comes first, without a code.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
    await launch();
    await until('choix au lancement', () => has(ProfilesPage));
    expect(has(StagePage), isFalse);
    await tester.tap(find.text('Léo'));
    await until('enfant au lancement', () => has(StagePage));
    await until('ses chaînes', () => library().shown.length == 2);

    // Closed there, it opens again on the same lock.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 500));
    await launch();
    await until('choix après l’enfant', () => has(ProfilesPage));
    await capture(tester, '9-choix-verrouille');
    await tester.tap(find.text('Principal'));
    await code(right);
    await until('sorti avec le code',
        () => has(StagePage) && library().visible.length == 8);
    await tester.pumpWidget(const SizedBox());
    await playback.stop();
  });
}
