import '../models/catchup.dart';
import '../models/channel.dart';
import '../models/programme.dart';

final _placeholder = RegExp(r'\$?\{([A-Za-z-]+)(?::([^}]+))?\}');

/// True when [programme] has started and is still kept by the server.
bool canReplay(Channel channel, Programme programme, DateTime now) {
  final catchup = channel.catchup;
  return catchup != null &&
      programme.start.isBefore(now) &&
      programme.start.isAfter(now.subtract(Duration(days: catchup.days)));
}

/// Addresses of a past programme, from its start, the most common first.
/// Xtream servers do not all know the same ones.
List<Uri> catchupUrls(Channel channel, Programme programme, DateTime now) {
  final catchup = channel.catchup;
  if (catchup == null) return const [];
  final live = channel.streamUrl;
  final start = _seconds(programme.start);
  final length = programme.stop.difference(programme.start);
  if (catchup.mode == CatchupMode.xtream) {
    return _xtream(live, programme, length, catchup);
  }
  final url = switch (catchup.mode) {
    CatchupMode.xtream => null,
    CatchupMode.shift => live.replace(queryParameters: {
        ...live.queryParameters,
        'utc': '$start',
        'lutc': '${_seconds(now)}',
      }),
    CatchupMode.flussonic => live.replace(pathSegments: [
        ...live.pathSegments.take(live.pathSegments.length - 1),
        'archive-$start-${length.inSeconds}.m3u8',
      ]),
    CatchupMode.append =>
      Uri.tryParse('$live${_fill(catchup.template, programme, now)}'),
    CatchupMode.template =>
      Uri.tryParse(_fill(catchup.template, programme, now)),
  };
  return [?url];
}

List<Uri> _xtream(
  Uri live,
  Programme programme,
  Duration length,
  Catchup catchup,
) {
  final parts = live.pathSegments;
  if (parts.length != 4) return const [];
  final start = programme.start.toUtc().add(catchup.serverOffset);
  final minutes = (length.inSeconds / 60).ceil();
  final moment = _format('Y-m-d:H-M', start);
  final id = parts[3].split('.').first;
  Uri path(String file) => live.replace(
        pathSegments: [
          'timeshift', parts[1], parts[2], '$minutes', moment, file, //
        ],
      );
  return [
    path(parts[3]),
    live.replace(
      path: '/streaming/timeshift.php',
      queryParameters: {
        'username': parts[1],
        'password': parts[2],
        'stream': id,
        'start': moment,
        'duration': '$minutes',
      },
    ),
    path('$id.m3u8'),
  ];
}

String _fill(String template, Programme programme, DateTime now) {
  final start = programme.start.toUtc();
  return template.replaceAllMapped(_placeholder, (match) {
    final option = match.group(2);
    String moment(DateTime time) =>
        option == null ? '${_seconds(time)}' : _format(option, time.toUtc());
    String length(Duration value) =>
        '${value.inSeconds ~/ (int.tryParse(option ?? '') ?? 1).clamp(1, 86400)}';
    return switch (match.group(1)!) {
      'utc' || 'start' => moment(start),
      'utcend' || 'end' => moment(programme.stop),
      'lutc' || 'now' || 'timestamp' => moment(now),
      'duration' => length(programme.stop.difference(start)),
      'offset' => length(now.difference(start)),
      'Y' || 'm' || 'd' || 'H' || 'M' || 'S' => _format(match.group(1)!, start),
      _ => match.group(0)!,
    };
  });
}

String _format(String pattern, DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return pattern.split('').map((letter) => switch (letter) {
        'Y' => '${time.year}',
        'm' => two(time.month),
        'd' => two(time.day),
        'H' => two(time.hour),
        'M' => two(time.minute),
        'S' => two(time.second),
        _ => letter,
      }).join();
}

int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
