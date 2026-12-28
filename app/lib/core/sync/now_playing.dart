import '../library.dart';
import '../models/programme.dart';
import '../models/video_title.dart';

enum PlayingKind { live, replay, video }

/// What a device plays, told to the others: enough to go on with it there.
/// Never an address: it holds the password.
class NowPlaying {
  const NowPlaying({
    required this.kind,
    required this.sourceId,
    required this.key,
    required this.name,
    this.at = Duration.zero,
    this.paused = false,
    this.programme,
    this.title,
    this.episode,
  });

  factory NowPlaying.channel(
    LibraryChannel item, {
    Programme? onAir,
    Programme? replay,
    Duration at = Duration.zero,
    bool paused = false,
  }) =>
      NowPlaying(
        kind: replay == null ? PlayingKind.live : PlayingKind.replay,
        sourceId: item.sourceId,
        key: item.key,
        name: item.name,
        programme: replay ?? onAir,
        at: replay == null ? Duration.zero : at,
        paused: paused,
      );

  factory NowPlaying.video(
    Feature video, {
    required Duration at,
    required bool paused,
  }) =>
      NowPlaying(
        kind: PlayingKind.video,
        sourceId: video.title.sourceId,
        key: video.key,
        name: video.fullName,
        title: video.title,
        episode: video.episode,
        at: at,
        paused: paused,
      );

  factory NowPlaying.fromJson(Map<String, Object?> json) => NowPlaying(
        kind: PlayingKind.values.byName(json['kind']! as String),
        sourceId: json['source']! as String,
        key: json['key']! as String,
        name: json['name']! as String,
        at: Duration(seconds: json['at']! as int),
        paused: json['paused']! as bool,
        programme: switch (json['programme']) {
          final String title => Programme(
              guideId: '',
              title: title,
              start: _time(json['start']),
              stop: _time(json['stop']),
            ),
          _ => null,
        },
        title: switch (json['title']) {
          final Map<Object?, Object?> title => VideoTitle(
              sourceId: json['source']! as String,
              id: title['id']! as String,
              kind: TitleKind.values.byName(title['kind']! as String),
              name: title['name']! as String,
              poster: Uri.tryParse(title['poster'] as String? ?? ''),
              extension: title['extension']! as String,
            ),
          _ => null,
        },
        episode: switch (json['episode']) {
          final Map<Object?, Object?> episode => Episode(
              id: episode['id']! as String,
              season: episode['season']! as int,
              number: episode['number']! as int,
              name: episode['name']! as String,
              extension: episode['extension']! as String,
            ),
          _ => null,
        },
      );

  static DateTime _time(Object? value) =>
      DateTime.fromMillisecondsSinceEpoch(value! as int, isUtc: true);

  final PlayingKind kind;
  final String sourceId;
  final String key;
  final String name;
  final Duration at;
  final bool paused;

  /// On the air, or watched again.
  final Programme? programme;
  final VideoTitle? title;
  final Episode? episode;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'source': sourceId,
        'key': key,
        'name': name,
        'at': at.inSeconds,
        'paused': paused,
        if (programme case final programme?) ...{
          'programme': programme.title,
          'start': programme.start.millisecondsSinceEpoch,
          'stop': programme.stop.millisecondsSinceEpoch,
        },
        if (title case final title?)
          'title': {
            'id': title.id,
            'kind': title.kind.name,
            'name': title.name,
            if (title.poster != null) 'poster': '${title.poster}',
            'extension': title.extension,
          },
        if (episode case final episode?)
          'episode': {
            'id': episode.id,
            'season': episode.season,
            'number': episode.number,
            'name': episode.name,
            'extension': episode.extension,
          },
      };
}

/// Something that plays on another device of the account.
class Elsewhere {
  const Elsewhere({
    required this.session,
    required this.device,
    required this.what,
    required this.since,
    required this.age,
  });

  final int session;
  final String device;
  final NowPlaying what;

  /// Milliseconds, on the clock of the service.
  final int since;

  /// How old [what] is.
  final Duration age;

  /// Where the other device is now.
  Duration get at => what.paused ? what.at : what.at + age;
}
