import '../models/video_title.dart';

Uri? _uri(Object? value) => value is String ? Uri.tryParse(value) : null;

Map<String, Object?> titleToJson(VideoTitle t) => {
      'source': t.sourceId,
      'id': t.id,
      'name': t.name,
      'group': t.group,
      'poster': t.poster?.toString(),
      'year': t.year,
      'rating': t.rating,
      'added': t.added,
      'extension': t.extension,
      'tmdb': t.tmdbId,
      if (t.summary case final summary?) 'summary': detailsToJson(summary),
    };

VideoTitle titleFromJson(TitleKind kind, Map<Object?, Object?> json) =>
    VideoTitle(
      sourceId: json['source']! as String,
      id: json['id']! as String,
      kind: kind,
      name: json['name']! as String,
      group: json['group']! as String,
      poster: _uri(json['poster']),
      year: json['year']! as String,
      rating: (json['rating']! as num).toDouble(),
      added: json['added']! as int,
      extension: json['extension']! as String,
      tmdbId: json['tmdb'] as int? ?? 0,
      summary: switch (json['summary']) {
        final Map<Object?, Object?> summary => detailsFromJson(summary),
        _ => null,
      },
    );

Map<String, Object?> detailsToJson(TitleDetails d) => {
      'plot': d.plot,
      'genre': d.genre,
      'cast': d.cast,
      'director': d.director,
      'length': d.length.inSeconds,
      'backdrop': d.backdrop?.toString(),
      'episodes': [
        for (final e in d.episodes)
          {
            'id': e.id,
            'season': e.season,
            'number': e.number,
            'name': e.name,
            'plot': e.plot,
            'picture': e.picture?.toString(),
            'length': e.length.inSeconds,
            'extension': e.extension,
          },
      ],
    };

TitleDetails detailsFromJson(Map<Object?, Object?> json) => TitleDetails(
      plot: json['plot']! as String,
      genre: json['genre']! as String,
      cast: json['cast']! as String,
      director: json['director']! as String,
      length: Duration(seconds: json['length']! as int),
      backdrop: _uri(json['backdrop']),
      episodes: [
        for (final item in (json['episodes']! as List).cast<Map>())
          Episode(
            id: item['id'] as String,
            season: item['season'] as int,
            number: item['number'] as int,
            name: item['name'] as String,
            plot: item['plot'] as String,
            picture: _uri(item['picture']),
            length: Duration(seconds: item['length'] as int),
            extension: item['extension'] as String,
          ),
      ],
    );
