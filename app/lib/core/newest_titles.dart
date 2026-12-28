import 'models/video_title.dart';
import 'storage/title_json.dart';

/// The titles added last, kept on the device: the home page shows them at once
/// and does not ask for a whole catalogue at each start.
class NewestTitles {
  const NewestTitles(this.titles, this.askedAt, this.sources);

  static const most = 60;

  final List<VideoTitle> titles;
  final DateTime askedAt;

  /// Those that were asked: with another one, this is out of date.
  final Set<String> sources;

  Map<String, Object?> toJson() => {
        'at': askedAt.millisecondsSinceEpoch,
        'sources': [...sources],
        'titles': [for (final t in titles) titleToJson(t)],
      };

  /// Null when it is not what was written, or before the numbers of TMDB.
  static NewestTitles? read(TitleKind kind, Object? json) {
    try {
      final map = json! as Map;
      final items = (map['titles'] as List).cast<Map>();
      if (items.any((item) => !item.containsKey('tmdb'))) return null;
      return NewestTitles(
        [
          for (final item in items) titleFromJson(kind, item),
        ],
        DateTime.fromMillisecondsSinceEpoch(map['at'] as int),
        {...(map['sources'] as List).cast<String>()},
      );
    } on Object {
      return null;
    }
  }
}
