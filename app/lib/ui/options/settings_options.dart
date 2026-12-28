import 'package:material_ui/material_ui.dart';

import '../../core/catalogue.dart';
import '../../core/languages.dart';
import '../../core/library.dart';
import '../../core/network/resolver.dart';
import '../../core/settings.dart';
import '../../core/sync/account_sync.dart';
import '../../core/update/updater.dart';
import '../account_dialog.dart';
import '../messages.dart';
import '../phone/phone.dart';
import '../update_dialog.dart';
import 'network_options.dart';
import 'options_panel.dart';
import 'source_options.dart';

String _yes(int value) => value == 1 ? 'Oui' : 'Non';
String _seconds(int value) => '$value s';
String _recentAfter(int value) =>
    value == 0 ? 'Tout de suite' : 'Après $value min';
String _recentHours(int value) => switch (value) {
      0 => 'Jamais',
      168 => 'Après 7 jours',
      _ => 'Après $value h',
    };
String _sound(int value) =>
    value == anyLanguage ? 'Première piste' : preferredLanguages[value - 1].name;
String _subtitles(int value) =>
    value == anyLanguage ? 'Selon la vidéo' : preferredLanguages[value - 1].name;
String _before(int value) => value == 0 ? 'À l’heure' : '$value min avant';

const _labels = <Setting, (IconData, String, String Function(int))>{
  Setting.resumeLast: (
    Icons.live_tv_rounded,
    'Ouvrir la dernière chaîne',
    _yes,
  ),
  Setting.refreshHours: (Icons.sync_rounded, 'Mise à jour', _hours),
  Setting.recentAfter: (
    Icons.playlist_add_rounded,
    'Ajout aux récentes',
    _recentAfter,
  ),
  Setting.recentHours: (
    Icons.auto_delete_outlined,
    'Retrait des récentes',
    _recentHours,
  ),
  Setting.textPercent: (Icons.format_size_rounded, 'Taille du texte', _percent),
  Setting.preview: (Icons.preview_rounded, 'Aperçu avant plein écran', _yes),
  Setting.numbers: (Icons.tag_rounded, 'Numéros des chaînes', _numbers),
  Setting.rowHeight: (Icons.density_medium_rounded, 'Hauteur des lignes', _row),
  Setting.arrows: (Icons.swap_vert_rounded, 'Haut et Bas', _arrows),
  Setting.bandSeconds: (Icons.timer_outlined, 'Durée du bandeau', _seconds),
  Setting.replayMinutes: (
    Icons.fast_forward_rounded,
    'Saut en replay',
    _minutes,
  ),
  Setting.bufferSeconds: (
    Icons.downloading_rounded,
    'Avance gardée au départ',
    _seconds,
  ),
  Setting.hardware: (Icons.memory_rounded, 'Décodage matériel', _yes),
  Setting.soundLanguage: (Icons.audiotrack_rounded, 'Langue du son', _sound),
  Setting.subtitleLanguage: (
    Icons.subtitles_outlined,
    'Langue des sous-titres',
    _subtitles,
  ),
  Setting.remindBefore: (Icons.notifications_none_rounded, 'Rappel', _before),
};

String _numbers(int value) => switch (value) {
      Setting.placeNumbers => 'Dans le groupe',
      Setting.sourceNumbers => 'De la source',
      _ => 'Masqués',
    };
String _hours(int value) =>
    value == 0 ? 'À chaque ouverture' : 'Toutes les $value h';
String _percent(int value) => '$value %';
String _minutes(int value) => '$value min';
String _row(int value) => switch (value) {
      44 => 'Serrée',
      52 => 'Normale',
      _ => 'Large',
    };
String _arrows(int value) => switch (value) {
      0 => 'Ouvrir le bandeau',
      1 => 'Zapping, Haut : suivante',
      _ => 'Zapping, Haut : précédente',
    };

/// Every setting, by subject. OK goes to the next value.
Future<void> showSettings(
  BuildContext context,
  Library library,
  Catalogue catalogue, {
  required VoidCallback onAddSource,
  required AccountSync account,
  required VoidCallback onAccount,
  required String profile,
  required VoidCallback onProfiles,
  required ValueGetter<String> colour,
  required VoidCallback onColour,
  required Updater? updater,
  required VoidCallback onUpdate,
}) {
  // Neither arrows nor a timeline there.
  final phone = Phone.of(context);
  Option setting(Setting setting) {
    final (icon, label, name) = _labels[setting]!;
    return Option(
      icon,
      label,
      () => library.choose(setting, library.settings.following(setting)),
      value: name(library.settings[setting]),
      stays: true,
    );
  }

  Option section(IconData icon, String title, List<Option> Function() lines) =>
      Option(
        icon,
        title,
        () => showOptions(
          context,
          title: title,
          subtitle: phone
              ? 'Touchez une valeur pour la changer'
              : 'OK pour changer une valeur',
          changes: library,
          options: lines,
        ),
        stays: true,
      );

  return showOptions(
    context,
    title: 'Réglages',
    changes:
        Listenable.merge([library, catalogue, account, updater, resolver]),
    options: () => [
      Option(
        Icons.account_circle_outlined,
        'Mon compte',
        onAccount,
        value: accountState(account),
        stays: true,
      ),
      Option(
        Icons.people_outline_rounded,
        'Profils',
        onProfiles,
        value: profile,
        stays: true,
      ),
      section(Icons.playlist_play_rounded, 'Sources et chaînes', () => [
            if (library.sources.isNotEmpty) const Option.title('Vos sources'),
            ...sourceLines(context, library, catalogue),
            Option(
              Icons.add_link_rounded,
              'Ajouter une source',
              onAddSource,
              stays: true,
            ),
            const Option.title('Toutes les sources'),
            Option(
              Icons.sync_rounded,
              'Mettre à jour maintenant',
              () {
                library.refresh();
                catalogue.refresh();
              },
              value: _updated(library),
              stays: true,
            ),
            setting(Setting.refreshHours),
            if (library.hiddenChannels.isNotEmpty)
              Option(
                Icons.visibility_outlined,
                'Réafficher les chaînes masquées',
                library.showHiddenChannels,
                value: '${library.hiddenChannels.length}',
                stays: true,
              ),
          ]),
      section(Icons.grid_view_rounded, 'Guide TV', () => [
            if (!phone) setting(Setting.preview),
            setting(Setting.numbers),
            if (!phone) setting(Setting.rowHeight),
            const Option.title('Décalage du guide, par source'),
            for (final source in library.sources)
              Option(
                Icons.schedule_rounded,
                source.name,
                () => library.setGuideOffset(
                  source.id,
                  _nextOffset(library.guideOffset(source.id)),
                ),
                value: _offset(library.guideOffset(source.id)),
                stays: true,
              ),
          ]),
      section(Icons.tv_rounded,
          phone ? 'Affichage' : 'Affichage et télécommande', () => [
            Option(
              Icons.palette_outlined,
              'Couleur',
              onColour,
              value: colour(),
              stays: true,
            ),
            setting(Setting.textPercent),
            setting(Setting.bandSeconds),
            if (!phone) setting(Setting.arrows),
            setting(Setting.resumeLast),
            setting(Setting.recentAfter),
            setting(Setting.recentHours),
          ]),
      section(Icons.play_circle_outline_rounded, 'Lecture', () => [
            const Option.title('Dès la prochaine chaîne ou vidéo'),
            setting(Setting.soundLanguage),
            setting(Setting.subtitleLanguage),
            const Option.title('Image et déplacements'),
            setting(Setting.bufferSeconds),
            setting(Setting.hardware),
            setting(Setting.replayMinutes),
          ]),
      Option(
        Icons.dns_outlined,
        'Réseau',
        () => showNetwork(context, library, probe: account.server.host),
        value: dnsState(),
        stays: true,
      ),
      setting(Setting.remindBefore),
      if (updater != null)
        Option(
          Icons.system_update_alt_rounded,
          'Version d’Alpha',
          onUpdate,
          value: updateState(updater),
          stays: true,
        ),
    ],
  );
}

String _updated(Library library) {
  final time = library.updatedAt;
  if (library.loading || library.guideStatus == GuideStatus.loading) {
    return 'En cours…';
  }
  return time == null
      ? 'Jamais'
      : '${dayName(time, DateTime.now())} ${clock(time)}';
}

/// From -12 h to +12 h, one hour at a time.
int _nextOffset(int minutes) => minutes >= 720 ? -720 : minutes + 60;

String _offset(int minutes) =>
    minutes == 0 ? 'Aucun' : '${minutes > 0 ? '+' : '−'}${minutes.abs() ~/ 60} h';
