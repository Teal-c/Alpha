import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/channel.dart';
import '../models/source.dart';
import 'm3u_parser.dart';
import 'source_exception.dart';
import 'xtream_client.dart';

class LoadedSource {
  const LoadedSource({required this.channels, required this.guideUrls});

  final List<Channel> channels;
  final List<Uri> guideUrls;
}

Future<LoadedSource> loadSource(Source source) async {
  final loaded = switch (source.kind) {
    SourceKind.xtream => await _loadXtream(source),
    SourceKind.m3uUrl => _fromPlaylist(await _download(source.location)),
    SourceKind.m3uFile => _fromPlaylist(await _readFile(source.location)),
  };
  final override = Uri.tryParse(source.guideUrl.trim());
  if (override == null || !override.hasScheme) return loaded;
  return LoadedSource(channels: loaded.channels, guideUrls: [override]);
}

Future<LoadedSource> _loadXtream(Source source) async {
  final account = XtreamAccount(
    server: source.location,
    username: source.username,
    password: source.password,
  );
  final client = XtreamClient(account);
  try {
    final offset = await client.signIn();
    return LoadedSource(
      channels: await client.liveChannels(serverOffset: offset),
      guideUrls: [account.guideUrl],
    );
  } finally {
    client.close();
  }
}

LoadedSource _fromPlaylist(List<int> bytes) {
  final playlist = parseM3u(utf8.decode(bytes, allowMalformed: true));
  return LoadedSource(
    channels: playlist.channels,
    guideUrls: playlist.guideUrls,
  );
}

Future<List<int>> _download(String location) async {
  final url = Uri.tryParse(location.trim());
  if (url == null || !(url.isScheme('http') || url.isScheme('https'))) {
    throw const SourceException(SourceFailure.invalidContent);
  }
  final http.Response response;
  try {
    response = await http.get(url).timeout(const Duration(seconds: 60));
  } on Exception {
    throw const SourceException(SourceFailure.unreachable);
  }
  if (response.statusCode != 200) {
    throw SourceException(
      SourceFailure.refused,
      statusCode: response.statusCode,
    );
  }
  return response.bodyBytes;
}

Future<List<int>> _readFile(String path) async {
  try {
    return await File(path.trim()).readAsBytes();
  } on FileSystemException {
    throw const SourceException(SourceFailure.unreachable);
  }
}
