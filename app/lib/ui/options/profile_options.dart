import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/library.dart';
import '../../core/profiles.dart';
import '../../playback/viewing.dart';
import '../code_pad.dart';
import '../alpha_theme.dart';
import 'options_panel.dart';
import 'source_options.dart';
import 'text_prompt.dart';

/// Adds, renames, locks and removes the profiles. They are kept by the
/// account, which is also where a forgotten code is changed.
Future<void> showProfiles(
  BuildContext context,
  Viewing viewing, {
  required Uri server,
  required VoidCallback onSwitch,
}) {
  final profiles = viewing.profiles;
  return showOptions(
    context,
    title: 'Profils',
    subtitle: 'Favoris, historique, liste et groupes de chacun.',
    changes: profiles,
    options: () => [
      for (final profile in profiles.all)
        Option(
          profile.code == null
              ? Icons.person_outline_rounded
              : Icons.lock_outline_rounded,
          profile.name,
          () => unawaited(_openProfile(context, viewing, profile, server)),
          value: profile.id == viewing.store.profile ? 'Ouvert' : null,
          stays: true,
        ),
      if (profiles.all.length < Profiles.most)
        Option(
          Icons.person_add_alt_rounded,
          'Ajouter un profil',
          () => unawaited(_add(context, viewing)),
          stays: true,
        ),
      if (profiles.areSeveral)
        Option(Icons.switch_account_outlined, 'Ouvrir un autre profil', onSwitch),
    ],
  );
}

Future<void> _add(BuildContext context, Viewing viewing) async {
  final name = await askText(
    context,
    title: 'Nouveau profil',
    initial: '',
    help: 'Il démarre avec les groupes masqués du premier profil.',
  );
  final chosen = name?.trim() ?? '';
  if (chosen.isNotEmpty) await viewing.addProfile(chosen);
}

/// The code of another profile is not taken away without typing it.
Future<void> _openProfile(
  BuildContext context,
  Viewing viewing,
  Profile profile,
  Uri server,
) async {
  final allowed = profile.code == null ||
      profile.id == viewing.store.profile ||
      await askCode(
        context,
        viewing.profiles,
        profile,
        server,
        reason: 'Pour modifier ce profil.',
      );
  if (allowed && context.mounted) {
    await _showProfile(context, viewing, profile.id);
  }
}

String codeUseName(CodeUse use) => switch (use) {
      CodeUse.enter => 'Pour entrer',
      CodeUse.leave => 'Pour sortir',
      CodeUse.both => 'Pour entrer et sortir',
    };

Future<void> _showProfile(BuildContext context, Viewing viewing, String id) {
  final profiles = viewing.profiles;
  final open = id == viewing.store.profile;
  Profile profile() => profiles.of(id);
  return showOptions(
    context,
    title: profile().name,
    changes: Listenable.merge([profiles, viewing.library, viewing.catalogue]),
    options: () => [
      Option(
        Icons.edit_outlined,
        'Renommer',
        () => unawaited(_rename(context, profiles, profile())),
      ),
      Option(
        Icons.palette_outlined,
        'Couleur',
        () => unawaited(showColours(context, profiles, id)),
        value: colourName(profile()),
        stays: true,
      ),
      const Option.title('Groupes'),
      Option(
        Icons.checklist_rounded,
        'Afficher',
        () => profiles.put(profile().withPicked(!profile().picked)),
        value: profile().picked ? 'Seulement les cochés' : 'Tout sauf les masqués',
        stays: true,
      ),
      if (open)
        Option(
          Icons.folder_outlined,
          'Choisir les groupes',
          () => unawaited(
            showPicked(context, viewing.library, viewing.catalogue),
          ),
          stays: true,
        ),
      const Option.title('Code'),
      ..._codeOptions(context, profiles, profile()),
      if (!profile().isMain && !open) ...[
        const Option.title('Supprimer'),
        Option(
          Icons.delete_outline_rounded,
          'Supprimer ce profil',
          () => unawaited(_remove(context, viewing, profile())),
        ),
      ],
    ],
  );
}

String colourName(Profile profile) =>
    profileTones[profile.tone % profileTones.length].name;

/// Seen at once on the page behind: the panel stays to try another one.
Future<void> showColours(BuildContext context, Profiles profiles, String id) =>
    showOptions(
      context,
      title: 'Couleur',
      subtitle: 'Celle de ${profiles.of(id).name}, sur tous vos appareils.',
      changes: profiles,
      start: profiles.of(id).tone % profileTones.length,
      options: () => [
        for (final (index, tone) in profileTones.indexed)
          Option(
            Icons.circle,
            tone.name,
            () => profiles.put(profiles.of(id).withTone(index)),
            value: profiles.of(id).tone % profileTones.length == index
                ? 'Choisie'
                : null,
            tint: tone.color,
            stays: true,
          ),
      ],
    );

List<Option> _codeOptions(
  BuildContext context,
  Profiles profiles,
  Profile profile,
) {
  if (profile.code == null) {
    return [
      Option(
        Icons.lock_outline_rounded,
        'Mettre un code',
        () => unawaited(_lock(context, profiles, profile.id)),
        stays: true,
      ),
    ];
  }
  return [
    Option(
      Icons.meeting_room_outlined,
      'Demandé',
      () => profiles.put(profile.withUse(
        CodeUse.values[(profile.use.index + 1) % CodeUse.values.length],
      )),
      value: codeUseName(profile.use),
      stays: true,
    ),
    Option(
      Icons.password_rounded,
      'Changer le code',
      () async {
        if (await chooseCode(context) case final code?) {
          profiles.put(profiles.of(profile.id).withCode(code));
        }
      },
      stays: true,
    ),
    Option(
      Icons.lock_open_rounded,
      'Retirer le code',
      () => profiles.put(profile.withCode(null)),
      stays: true,
    ),
  ];
}

/// A code, then when it is asked for.
Future<void> _lock(BuildContext context, Profiles profiles, String id) async {
  final code = await chooseCode(context);
  if (code == null || !context.mounted) return;
  await showOptions(
    context,
    title: 'Quand le demander ?',
    subtitle: 'Pour sortir : aussi pour ouvrir les réglages.',
    changes: profiles,
    options: () => [
      for (final use in CodeUse.values)
        Option(
          switch (use) {
            CodeUse.enter => Icons.login_rounded,
            CodeUse.leave => Icons.logout_rounded,
            CodeUse.both => Icons.sync_alt_rounded,
          },
          codeUseName(use),
          () => profiles.put(profiles.of(id).withCode(code).withUse(use)),
        ),
    ],
  );
}

Future<void> _rename(
  BuildContext context,
  Profiles profiles,
  Profile profile,
) async {
  final name = await askText(
    context,
    title: 'Renommer le profil',
    initial: profile.name,
  );
  final chosen = name?.trim() ?? '';
  if (chosen.isNotEmpty) {
    profiles.put(profiles.of(profile.id).withName(chosen));
  }
}

Future<void> _remove(BuildContext context, Viewing viewing, Profile profile) =>
    showOptions(
      context,
      title: 'Supprimer ${profile.name} ?',
      subtitle: 'Ses favoris, son historique et sa liste disparaissent de tous '
          'vos appareils.',
      changes: viewing.profiles,
      options: () => [
        Option(Icons.arrow_back_rounded, 'Garder', () {}),
        Option(
          Icons.delete_outline_rounded,
          'Supprimer partout',
          () => viewing.removeProfile(profile),
        ),
      ],
    );

/// The groups of the open profile: channels, films and series.
Future<void> showPicked(
  BuildContext context,
  Library library,
  Catalogue catalogue,
) =>
    showOptions(
      context,
      title: 'Choisir les groupes',
      subtitle: library.picked
          ? 'Un nouveau groupe de la source reste caché.'
          : 'Un nouveau groupe de la source s’affiche.',
      changes: Listenable.merge([library, catalogue]),
      options: () => [
        for (final source in library.sources) ...[
          if (library.hasSeveralSources) Option.title(source.name),
          ...sourceGroupLines(context, library, catalogue, source),
        ],
      ],
    );
