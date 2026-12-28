import '../hidden_groups.dart';
import '../search.dart';

enum TitleKind { film, series }

/// A film or a series, as listed by its source.
class VideoTitle {
  VideoTitle({
    required this.sourceId,
    required this.id,
    required this.kind,
    required this.name,
    this.group = '',
    this.poster,
    this.year = '',
    this.rating = 0,
    this.added = 0,
    this.extension = 'mp4',
    this.tmdbId = 0,
    this.summary,
  });

  /// Enough to ask its source about it, from [key]. Null for another key.
  static VideoTitle? ofKey(String key) {
    final parts = RegExp(r'^([^/]+)/(film|series):(.+)$').firstMatch(key);
    return parts == null
        ? null
        : VideoTitle(
            sourceId: parts[1]!,
            id: parts[3]!,
            kind: TitleKind.values.byName(parts[2]!),
            name: '',
          );
  }

  final String sourceId;
  final String id;
  final TitleKind kind;
  final String name;
  final String group;
  final Uri? poster;
  final String year;

  /// Out of ten, zero when unknown.
  final double rating;

  /// Seconds since 1970, to sort the latest first.
  final int added;
  final String extension;

  /// Its number on TMDB, zero when the source does not say.
  final int tmdbId;

  /// What the list already says of it, without the episodes.
  final TitleDetails? summary;

  late final String key = '$sourceId/${kind.name}:$id';
  late final SourceGroup sourceGroup = (source: sourceId, name: group);
  late final String searchText = fold(name);
}

class TitleDetails {
  const TitleDetails({
    this.plot = '',
    this.genre = '',
    this.cast = '',
    this.director = '',
    this.length = Duration.zero,
    this.backdrop,
    this.episodes = const [],
  });

  final String plot;
  final String genre;
  final String cast;
  final String director;
  final Duration length;
  final Uri? backdrop;
  final List<Episode> episodes;

  /// With what [other] knows and this one does not.
  TitleDetails or(TitleDetails? other) => other == null
      ? this
      : TitleDetails(
          plot: plot.isEmpty ? other.plot : plot,
          genre: genre.isEmpty ? other.genre : genre,
          cast: cast.isEmpty ? other.cast : cast,
          director: director.isEmpty ? other.director : director,
          length: length == Duration.zero ? other.length : length,
          backdrop: backdrop ?? other.backdrop,
          episodes: episodes,
        );
}

class Episode {
  const Episode({
    required this.id,
    required this.season,
    required this.number,
    required this.name,
    this.plot = '',
    this.picture,
    this.length = Duration.zero,
    this.extension = 'mp4',
  });

  final String id;
  final int season;
  final int number;
  final String name;
  final String plot;
  final Uri? picture;
  final Duration length;
  final String extension;
}

/// Something to play from start to end: a film or an episode. Its address
/// holds the password: it is never written nor shown.
class Feature {
  const Feature({
    required this.key,
    required this.title,
    required this.url,
    this.episode,
  });

  final String key;
  final VideoTitle title;
  final Episode? episode;
  final Uri url;

  String get fullName => switch (episode) {
        null => title.name,
        final e => '${title.name}, S${e.season} É${e.number}',
      };
}
