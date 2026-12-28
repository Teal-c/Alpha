import 'dart:convert';

import '../guide/guide_loader.dart';
import '../models/programme.dart';
import 'xtream_titles.dart';

/// The programmes of one channel, as the server gives them: the texts are in
/// base 64, on most servers.
List<Programme> parseProgrammes(Object? body, String guideId) {
  final listings = body is Map ? body['epg_listings'] : null;
  if (listings is! List) return const [];
  final now = DateTime.now().toUtc();
  final from = now.subtract(const Duration(days: guideDaysBack));
  final to = now.add(const Duration(days: guideDaysAhead));
  return [
    for (final item in listings.whereType<Map>())
      if ((_time(item['start_timestamp']), _time(item['stop_timestamp']))
          case (final start?, final stop?)
          when stop.isAfter(start) && stop.isAfter(from) && start.isBefore(to))
        if (_text(item['title']) case final title?)
          Programme(
            guideId: guideId,
            title: title,
            start: start,
            stop: stop,
            description: _text(item['description']),
          ),
  ];
}

DateTime? _time(Object? value) {
  final seconds = int.tryParse('$value') ?? 0;
  return seconds <= 0
      ? null
      : DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
}

String? _text(Object? value) {
  final text = xtreamText(value);
  if (text == null) return null;
  try {
    return xtreamText(utf8.decode(base64.decode(base64.normalize(text))));
  } on FormatException {
    return text;
  }
}
