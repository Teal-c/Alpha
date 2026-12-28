import '../models/video_title.dart';

/// Servers mix numbers, strings and nulls for the same field.
String? xtreamText(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty || text == 'null' ? null : text;
}

int _number(Object? value) => double.tryParse('$value')?.round() ?? 0;

Uri? _image(Object? value) {
  final text = value is List ? value.firstOrNull : value;
  final url = Uri.tryParse(xtreamText(text) ?? '');
  return url != null && url.scheme.startsWith('http') ? url : null;
}

String _year(Map<Object?, Object?> item) {
  final text = xtreamText(item['year']) ??
      xtreamText(item['releaseDate']) ??
      xtreamText(item['release_date']) ??
      xtreamText(item['releasedate']) ??
      '';
  return RegExp(r'(19|20)\d\d').stringMatch(text) ?? '';
}

List<VideoTitle> parseTitles(
  Object? categories,
  List<Object?> items,
  String sourceId,
  TitleKind kind,
) {
  final groups = {
    if (categories is List)
      for (final item in categories.whereType<Map>())
        '${item['category_id']}': xtreamText(item['category_name']) ?? '',
  };
  final film = kind == TitleKind.film;
  return [
    for (final item in items.whereType<Map>())
      if (xtreamText(item[film ? 'stream_id' : 'series_id']) case final id?)
        VideoTitle(
          sourceId: sourceId,
          id: id,
          kind: kind,
          name: xtreamText(item['name']) ?? 'Sans titre',
          group: groups['${item['category_id']}'] ?? '',
          poster: _image(item[film ? 'stream_icon' : 'cover']),
          year: _year(item),
          rating: (double.tryParse('${item['rating']}') ?? 0).clamp(0, 10),
          added: _number(item[film ? 'added' : 'last_modified']),
          extension: xtreamText(item['container_extension']) ?? 'mp4',
          tmdbId: _number(item['tmdb_id'] ?? item['tmdb']),
          summary: _summary(item),
        ),
  ];
}

/// Null when the list says nothing more than the name.
TitleDetails? _summary(Map<Object?, Object?> item) {
  final about = _about(item);
  final empty = about.plot.isEmpty &&
      about.genre.isEmpty &&
      about.cast.isEmpty &&
      about.director.isEmpty &&
      about.backdrop == null;
  return empty ? null : about;
}

TitleDetails _about(
  Map<Object?, Object?> info, [
  List<Episode> episodes = const [],
]) =>
    TitleDetails(
      plot: xtreamText(info['plot']) ?? xtreamText(info['description']) ?? '',
      genre: xtreamText(info['genre']) ?? '',
      cast: xtreamText(info['cast']) ?? xtreamText(info['actors']) ?? '',
      director: xtreamText(info['director']) ?? '',
      length: Duration(seconds: _number(info['duration_secs'])),
      backdrop: _image(info['backdrop_path']),
      episodes: episodes,
    );

TitleDetails parseDetails(Object? body) {
  final info = body is Map && body['info'] is Map
      ? body['info'] as Map
      : const <Object?, Object?>{};
  final seasons = body is Map ? body['episodes'] : null;
  final lists = switch (seasons) {
    final Map<Object?, Object?> map => map.values,
    final List<Object?> list => list,
    _ => const <Object?>[],
  };
  final episodes = [
    for (final season in lists)
      if (season is List)
        for (final item in season.whereType<Map>())
          if (xtreamText(item['id']) case final id?) _episode(id, item),
  ]..sort((a, b) => a.season != b.season
      ? a.season.compareTo(b.season)
      : a.number.compareTo(b.number));
  return _about(info, episodes);
}

Episode _episode(String id, Map<Object?, Object?> item) {
  final info = item['info'] is Map ? item['info'] as Map : const {};
  final number = _number(item['episode_num']);
  return Episode(
    id: id,
    season: _number(item['season']),
    number: number,
    name: xtreamText(item['title']) ?? 'Épisode $number',
    plot: xtreamText(info['plot']) ?? xtreamText(info['overview']) ?? '',
    picture: _image(info['movie_image']) ?? _image(info['cover_big']),
    length: Duration(seconds: _number(info['duration_secs'])),
    extension: xtreamText(item['container_extension']) ?? 'mp4',
  );
}
