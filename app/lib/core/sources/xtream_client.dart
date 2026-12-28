import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/catchup.dart';
import '../models/channel.dart';
import '../models/programme.dart';
import '../models/video_title.dart';
import 'source_exception.dart';
import 'xtream_programmes.dart';
import 'xtream_titles.dart';

/// The start of the identifiers of its channels.
const xtreamPrefix = 'xtream:';

class XtreamAccount {
  XtreamAccount({
    required String server,
    required this.username,
    required this.password,
  }) : server = _normalise(server);

  final Uri server;
  final String username;
  final String password;

  static Uri _normalise(String value) {
    final text = value.trim();
    final url = Uri.tryParse(text.contains('://') ? text : 'http://$text');
    if (url == null ||
        url.host.isEmpty ||
        !(url.isScheme('http') || url.isScheme('https'))) {
      throw const SourceException(SourceFailure.invalidContent);
    }
    return Uri(
      scheme: url.scheme,
      host: url.host,
      port: url.hasPort ? url.port : null,
    );
  }

  Uri get guideUrl => server.replace(
        path: '/xmltv.php',
        queryParameters: {'username': username, 'password': password},
      );

  Uri api([String? action, Map<String, String> more = const {}]) => server.replace(
        path: '/player_api.php',
        queryParameters: {
          'username': username,
          'password': password,
          'action': ?action,
          ...more,
        },
      );

  Uri liveStream(String streamId) => server.replace(
        pathSegments: ['live', username, password, '$streamId.ts'],
      );

  /// [folder] is "movie" or "series".
  Uri video(String folder, String id, String extension) => server.replace(
        pathSegments: [folder, username, password, '$id.$extension'],
      );
}

class XtreamClient {
  XtreamClient(
    this.account, {
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final XtreamAccount account;
  final Duration timeout;
  final http.Client _client;

  /// Gives the difference between the clock of the server and UTC.
  Future<Duration> signIn() async {
    final body = await _get();
    final info = body is Map ? body['user_info'] : null;
    if (info is! Map) throw const SourceException(SourceFailure.invalidContent);
    if ('${info['auth']}' != '1') {
      throw const SourceException(SourceFailure.badCredentials);
    }
    return _clockOffset(body is Map ? body['server_info'] : null);
  }

  Future<List<Channel>> liveChannels({
    Duration serverOffset = Duration.zero,
  }) async {
    final [categories, streams] = await Future.wait([
      _get('get_live_categories'),
      _get('get_live_streams'),
    ]);
    if (categories is! List || streams is! List) {
      throw const SourceException(SourceFailure.invalidContent);
    }
    final groups = {
      for (final item in categories.whereType<Map>())
        '${item['category_id']}': xtreamText(item['category_name']) ?? '',
    };
    return [
      for (final item in streams.whereType<Map>())
        if (xtreamText(item['stream_id']) case final id?)
          Channel(
            id: '$xtreamPrefix$id',
            name: xtreamText(item['name']) ?? 'Sans nom',
            streamUrl: account.liveStream(id),
            group: groups['${item['category_id']}'] ?? '',
            logoUrl: Uri.tryParse(xtreamText(item['stream_icon']) ?? ''),
            guideId: xtreamText(item['epg_channel_id']),
            number: int.tryParse('${item['num']}'),
            catchup: _catchup(item, serverOffset),
          ),
    ];
  }

  Future<List<VideoTitle>> titles(String sourceId, TitleKind kind) async {
    final film = kind == TitleKind.film;
    final [categories, items] = await Future.wait([
      _get(film ? 'get_vod_categories' : 'get_series_categories'),
      _get(film ? 'get_vod_streams' : 'get_series'),
    ]);
    if (items is! List) {
      throw const SourceException(SourceFailure.invalidContent);
    }
    return parseTitles(categories, items, sourceId, kind);
  }

  /// The names of the groups alone: a light question.
  Future<List<String>> groupNames(TitleKind kind) async {
    final found = await _get(
      kind == TitleKind.film ? 'get_vod_categories' : 'get_series_categories',
    );
    if (found is! List) {
      throw const SourceException(SourceFailure.invalidContent);
    }
    return {
      for (final item in found.whereType<Map>())
        ?xtreamText(item['category_name']),
    }.toList();
  }

  Future<TitleDetails> details(VideoTitle title) async => parseDetails(
        title.kind == TitleKind.film
            ? await _get('get_vod_info', {'vod_id': title.id})
            : await _get('get_series_info', {'series_id': title.id}),
      );

  /// Past and coming programmes of one channel.
  Future<List<Programme>> programmes(Channel channel) async =>
      parseProgrammes(
        await _get('get_simple_data_table', {
          'stream_id': channel.id.substring(xtreamPrefix.length),
        }),
        channel.guideId ?? '',
      );

  void close() => _client.close();

  /// Network errors are replaced: the originals print the full URL, and with
  /// it the password.
  Future<Object?> _get([
    String? action,
    Map<String, String> more = const {},
  ]) async {
    final http.Response response;
    try {
      response = await _client
          .get(account.api(action, more))
          .timeout(timeout);
    } on Exception {
      throw const SourceException(SourceFailure.unreachable);
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw SourceException(
        SourceFailure.badCredentials,
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode != 200) {
      throw SourceException(
        SourceFailure.refused,
        statusCode: response.statusCode,
      );
    }
    try {
      return await _decode(response.bodyBytes);
    } on FormatException {
      throw const SourceException(SourceFailure.invalidContent);
    }
  }
}

/// Lists can weigh tens of megabytes: the large ones are read elsewhere, so
/// that the picture and the keys never stop.
Future<Object?> _decode(Uint8List bytes) async => bytes.length < 200000
    ? _read(bytes)
    : Isolate.run(() => _read(bytes));

Object? _read(Uint8List bytes) =>
    jsonDecode(utf8.decode(bytes, allowMalformed: true));

Catchup? _catchup(Map<Object?, Object?> item, Duration serverOffset) {
  final days = int.tryParse('${item['tv_archive_duration']}') ?? 0;
  if ('${item['tv_archive']}' != '1' || days < 1) return null;
  return Catchup(
    mode: CatchupMode.xtream,
    days: days,
    serverOffset: serverOffset,
  );
}

Duration _clockOffset(Object? info) {
  if (info is! Map) return Duration.zero;
  final local = DateTime.tryParse('${info['time_now']}Z');
  final seconds = int.tryParse('${info['timestamp_now']}');
  if (local == null || seconds == null) return Duration.zero;
  final utc = DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  // Time zones are multiples of a quarter of an hour.
  final quarters = (local.difference(utc).inSeconds / 900).round();
  return Duration(minutes: quarters * 15);
}
