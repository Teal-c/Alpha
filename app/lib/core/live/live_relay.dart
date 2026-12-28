import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'feed.dart';
import 'file_feed.dart';

/// Stands between a server that hangs up now and then and the player, which
/// sees a single stream without an end. Only this device can reach it, and only
/// with the address given by [open].
class LiveRelay {
  Future<HttpServer>? _server;
  int? _port;
  String? _word;
  Uri? _url;
  Map<String, String> _headers = const {};
  Following? _following;
  bool _isFile = false;

  /// True once the server sent something for the last address opened.
  bool answered = false;
  void Function()? _leave;

  /// The address to play in place of [url]. Ends what was relayed before.
  /// [following] is for a past programme, which goes on from where it was cut,
  /// and [isFile] for a video, where the player may move.
  Future<Uri> open(
    Uri url,
    Map<String, String> headers, {
    Following? following,
    bool isFile = false,
  }) async {
    close();
    final random = Random.secure();
    final dot = url.path.lastIndexOf('.');
    final kind = isFile && dot > url.path.lastIndexOf('/')
        ? url.path.substring(dot)
        : '.ts';
    final word = [
      for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16),
    ].join() + kind;
    _word = word;
    _url = url;
    _headers = headers;
    _following = following;
    _isFile = isFile;
    answered = false;
    final server = await (_server ??= _listen());
    return Uri.parse('http://127.0.0.1:${server.port}/$word');
  }

  /// True when [message] is about an address of before: the player tells it
  /// late, when something else is already opening.
  bool isLeftBehind(String message) {
    final word = _word;
    return message.contains('//127.0.0.1:$_port/') &&
        (word == null || !message.contains(word));
  }

  /// Hangs up at once: a subscription often allows a single connection.
  void close() {
    _word = null;
    _leave?.call();
    _leave = null;
  }

  Future<void> dispose() async {
    close();
    await (await _server)?.close(force: true);
  }

  Future<HttpServer> _listen() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _port = server.port;
    server.listen((request) => unawaited(_answer(request)));
    return server;
  }

  Future<void> _answer(HttpRequest request) async {
    final (url, answer) = (_url, request.response);
    if (url == null || request.uri.path != '/$_word') {
      answer.statusCode = HttpStatus.notFound;
      return answer.close();
    }
    _leave?.call();
    final headers = {
      HttpHeaders.userAgentHeader:
          ?request.headers.value(HttpHeaders.userAgentHeader),
      ..._headers,
    };
    try {
      _isFile
          ? await _giveFile(request, FileFeed(url, headers))
          : await _giveStream(answer, Feed(url, headers, _following), url);
    } on HandshakeException {
      // The player is less strict than Dart about certificates.
      await answer.redirect(url);
    } on Exception {
      // Never the error itself: it may hold the address, so the password.
      await _hangUp(answer);
    }
  }

  Future<void> _giveStream(HttpResponse answer, Feed feed, Uri url) async {
    _leave = feed.close;
    try {
      final first = await feed.call();
      if (first.statusCode != HttpStatus.ok) {
        answer.statusCode = first.statusCode;
        return await answer.close();
      }
      answered = true;
      // A list of pieces, whose addresses start from its own.
      if (first.headers.contentType?.subType.contains('mpegurl') ?? false) {
        return await answer.redirect(url);
      }
      answer
        ..bufferOutput = false
        ..headers.contentType = ContentType('video', 'mp2t');
      await answer.addStream(feed.bytes(first));
      await answer.close();
    } finally {
      feed.close();
    }
  }

  static const _told = [
    HttpHeaders.contentTypeHeader,
    HttpHeaders.contentRangeHeader,
    HttpHeaders.acceptRangesHeader,
  ];

  Future<void> _giveFile(HttpRequest request, FileFeed feed) async {
    _leave = feed.close;
    final answer = request.response;
    try {
      final first =
          await feed.call(request.headers.value(HttpHeaders.rangeHeader));
      answer.statusCode = first.statusCode;
      if (first.statusCode ~/ 100 != 2) return await answer.close();
      answered = true;
      for (final name in _told) {
        if (first.headers.value(name) case final value?) {
          answer.headers.set(name, value);
        }
      }
      answer
        ..bufferOutput = false
        ..contentLength = first.contentLength;
      await answer.addStream(feed.bytes(first));
      await answer.close();
    } finally {
      feed.close();
    }
  }

  static Future<void> _hangUp(HttpResponse answer) async {
    try {
      (await answer.detachSocket(writeHeaders: false)).destroy();
    } on Object {
      // Already gone.
    }
  }
}
