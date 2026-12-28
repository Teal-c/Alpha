/// Someone who plays in a film or a series.
class Person {
  const Person({required this.name, this.role = '', this.photo});

  final String name;
  final String role;
  final Uri? photo;
}

/// A trailer, an extract… on YouTube. [type] is the word of TMDB.
class TitleVideo {
  const TitleVideo({
    required this.id,
    required this.name,
    this.type = '',
    this.language = '',
    this.country = '',
  });

  final String id;
  final String name;
  final String type;
  final String language;
  final String country;

  Uri get picture => Uri.https('i.ytimg.com', '/vi/$id/mqdefault.jpg');
}

/// What TMDB says of a film or of a series, in French. The account service
/// asks for it: see site/src/titles.ts.
class TitleFacts {
  const TitleFacts({
    this.plot = '',
    this.rating = 0,
    this.backdrop,
    this.makers = const [],
    this.cast = const [],
    this.videos = const [],
  });

  /// For a title that TMDB does not have.
  static const none = TitleFacts();

  final String plot;

  /// Out of ten, zero when nobody voted.
  final double rating;
  final Uri? backdrop;
  final List<String> makers;
  final List<Person> cast;

  /// The French ones first, then the American ones.
  final List<TitleVideo> videos;

  bool get isEmpty =>
      plot.isEmpty && rating == 0 && cast.isEmpty && videos.isEmpty;

  static Uri? _uri(Object? value) =>
      value is String ? Uri.tryParse(value) : null;

  factory TitleFacts.fromJson(Map<Object?, Object?> json) => TitleFacts(
        plot: json['plot'] as String,
        rating: (json['rating'] as num).toDouble(),
        backdrop: _uri(json['backdrop']),
        makers: (json['makers'] as List).cast<String>(),
        cast: [
          for (final item in (json['cast'] as List).cast<Map>())
            Person(
              name: item['name'] as String,
              role: item['role'] as String,
              photo: _uri(item['photo']),
            ),
        ],
        videos: [
          for (final item in (json['videos'] as List).cast<Map>())
            TitleVideo(
              id: item['id'] as String,
              name: item['name'] as String,
              type: item['type'] as String,
              language: item['language'] as String,
              country: item['country'] as String,
            ),
        ],
      );

  Map<String, Object?> toJson() => {
        'plot': plot,
        'rating': rating,
        'backdrop': backdrop?.toString(),
        'makers': makers,
        'cast': [
          for (final person in cast)
            {
              'name': person.name,
              'role': person.role,
              'photo': person.photo?.toString(),
            },
        ],
        'videos': [
          for (final video in videos)
            {
              'id': video.id,
              'name': video.name,
              'type': video.type,
              'language': video.language,
              'country': video.country,
            },
        ],
      };
}
