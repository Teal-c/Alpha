import '../core/catalogue.dart';
import '../core/library.dart';
import '../core/models/programme.dart';
import '../core/shelf.dart';
import '../core/sources/source_exception.dart';
import 'widgets/groups_column.dart' show GroupEntry;

const _days = [
  'lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche',
];

const _months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août',
  'septembre', 'octobre', 'novembre', 'décembre',
];

String failureMessage(SourceFailure failure) => switch (failure) {
      SourceFailure.unreachable =>
        'Source injoignable. Vérifiez l’adresse et la connexion.',
      SourceFailure.refused => 'Le serveur a refusé la demande.',
      SourceFailure.badCredentials => 'Identifiant ou mot de passe refusé.',
      SourceFailure.invalidContent =>
        'Adresse ou contenu non reconnu : ce n’est ni une playlist M3U, ni un serveur Xtream.',
    };

String clock(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

String timeRange(Programme programme) =>
    '${clock(programme.start)} à ${clock(programme.stop)}';

/// "Aujourd’hui", "Hier", "Demain" or the day of the week.
String dayName(DateTime time, DateTime now) {
  final day = time.toLocal(), today = now.toLocal();
  final gap = DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  return switch (gap) {
    0 => 'Aujourd’hui',
    -1 => 'Hier',
    1 => 'Demain',
    _ => '${_days[day.weekday - 1][0].toUpperCase()}'
        '${_days[day.weekday - 1].substring(1)} ${day.day}',
  };
}

/// "Hier", "Lundi 22 décembre", "Samedi 3 mai 2025".
String dateName(DateTime time, DateTime now) {
  final day = time.toLocal();
  final name = dayName(day, now);
  if (!name.contains(' ')) return name;
  final year = day.year == now.toLocal().year ? '' : ' ${day.year}';
  return '$name ${_months[day.month - 1]}$year';
}

/// "1 masqué", "3 masqués".
String hiddenGroupsName(int count) => '$count masqué${count > 1 ? 's' : ''}';

/// When only the ticked groups are shown.
String shownGroupsName(int count) => '$count affiché${count > 1 ? 's' : ''}';

String shelfName(Shelf shelf) => switch (shelf.kind) {
      ShelfKind.all => 'Toutes les chaînes',
      ShelfKind.favourites => 'Favoris',
      ShelfKind.history => 'Récentes',
      ShelfKind.group => shelf.group!.name,
    };

/// "Sport, Maison" when there are several sources, else "Sport".
String openShelfName(Library library) => [
      shelfName(library.shelf),
      ?library.nameAmongSources(library.shelf.group?.source ?? ''),
    ].join(', ');

String openTitleShelfName(Catalogue catalogue) => [
      titleShelfName(catalogue.shelf),
      ?catalogue.nameAmongSources(catalogue.shelf.group?.source ?? ''),
    ].join(', ');

List<GroupEntry> groupEntries(Library library) => [
      for (final shelf in library.shelves)
        (
          source: library.nameAmongSources(shelf.group?.source ?? ''),
          label: shelfName(shelf),
          count: library.sizeOf(shelf),
        ),
    ];

List<GroupEntry> titleGroupEntries(Catalogue catalogue) => [
      for (final shelf in catalogue.shelves)
        (
          source: catalogue.nameAmongSources(shelf.group?.source ?? ''),
          label: titleShelfName(shelf),
          count: null,
        ),
    ];

String titleShelfName(TitleShelf shelf) => switch (shelf.kind) {
      TitleShelfKind.resume => 'Reprendre',
      TitleShelfKind.list => 'Ma liste',
      TitleShelfKind.latest => 'Derniers ajouts',
      TitleShelfKind.all => 'Tout le catalogue',
      TitleShelfKind.group => shelf.group!.name,
    };

/// "1 h 45", or "45 min" under an hour.
String lengthName(Duration length) => length.inHours > 0
    ? '${length.inHours} h ${(length.inMinutes % 60).toString().padLeft(2, '0')}'
    : '${length.inMinutes} min';

String episodeName(Episode episode) =>
    'Saison ${episode.season}, épisode ${episode.number}';

/// Without the "S01E05 - " that sources put before the name.
String episodeTitle(Episode episode) {
  final name =
      episode.name.replaceFirst(RegExp(r'^.*\bS\d+\s*E\d+\s*[-:.]*\s*'), '');
  return name.isEmpty ? 'Épisode ${episode.number}' : name;
}

String orderName(ChannelOrder order) => switch (order) {
      ChannelOrder.source => 'Source',
      ChannelOrder.name => 'Alphabétique',
      ChannelOrder.number => 'Numéros de la source',
    };

/// "1:05:09", or "05:09" under an hour.
String elapsed(Duration time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final rest = '${two(time.inMinutes % 60)}:${two(time.inSeconds % 60)}';
  return time.inHours > 0 ? '${time.inHours}:$rest' : rest;
}

const _languages = {
  'fr': 'Français', 'fre': 'Français', 'fra': 'Français',
  'en': 'Anglais', 'eng': 'Anglais', 'es': 'Espagnol', 'spa': 'Espagnol',
  'de': 'Allemand', 'ger': 'Allemand', 'deu': 'Allemand',
  'it': 'Italien', 'ita': 'Italien', 'pt': 'Portugais', 'por': 'Portugais',
  'ar': 'Arabe', 'ara': 'Arabe', 'qaa': 'Version originale',
  'qad': 'Audiodescription',
};

String trackName(String? title, String? language, int index) {
  final name = _languages[language?.toLowerCase()] ?? language;
  final parts = [?name, if (title != null && title != name) title];
  return parts.isEmpty ? 'Piste ${index + 1}' : parts.join(', ');
}

/// "30 s" or "2 min".
String stepName(Duration step) =>
    step.inSeconds < 60 ? '${step.inSeconds} s' : '${step.inMinutes} min';

/// "1", "1,25": as said in French.
String speedName(double speed) =>
    '$speed'.replaceFirst(RegExp(r'\.0$'), '').replaceFirst('.', ',');
