import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'package_file.dart';
import 'release.dart';
import 'update_installer.dart';

enum UpdateStatus { idle, checking, current, available, downloading, ready }

enum UpdateFailure { unreachable, damaged, folder, permission, install }

/// Looks for a new version, brings it in and hands over to it. Nothing is
/// installed without the person asking.
class Updater extends ChangeNotifier {
  Updater({
    this._server,
    required this.version,
    required this.build,
    required this.installer,
    this.key = releaseKey,
    this._failure,
    http.Client? client,
  }) : _client = client ?? http.Client();

  static const _patience = Duration(seconds: 20);
  static const _step = Duration(hours: 12);

  /// The site of the account. Null until it is known: nothing is asked.
  Uri? _server;
  final String version;
  final int build;
  final UpdateInstaller installer;
  final String key;
  final http.Client _client;
  Timer? _timer;
  bool _disposed = false;

  UpdateStatus _status = UpdateStatus.idle;
  UpdateStatus get status => _status;

  UpdateFailure? _failure;
  UpdateFailure? get failure => _failure;

  Release? _release;

  /// The newer version, once found.
  Release? get release => _release;

  /// From 0 to 1, while downloading.
  double get progress => _progress;
  double _progress = 0;

  bool get busy =>
      _status == UpdateStatus.checking || _status == UpdateStatus.downloading;

  bool get waiting => _release != null;

  void start() {
    unawaited(installer.clean());
    unawaited(check());
    _timer = Timer.periodic(_step, (_) => check());
  }

  /// The versions come from this site from now on.
  void follow(Uri site) {
    if (site == _server) return;
    _server = site;
    if (busy) return;
    _release = null;
    _status = UpdateStatus.idle;
    unawaited(check());
  }

  /// [asked] by the person: a failure is only told then.
  Future<void> check({bool asked = false}) async {
    final site = _server;
    if (site == null ||
        _status == UpdateStatus.checking ||
        _status == UpdateStatus.downloading ||
        _status == UpdateStatus.ready) {
      return;
    }
    if (asked) _failure = null;
    _tell(UpdateStatus.checking);
    try {
      final answer = await _client
          .get(site.resolve('/versions/${installer.platform}.json'))
          .timeout(_patience);
      if (answer.statusCode == 404) {
        _release = null;
      } else if (answer.statusCode != 200) {
        throw const HttpException('sheet');
      } else {
        final found = await Release.read(
          utf8.decode(answer.bodyBytes),
          platform: installer.platform,
          key: key,
        );
        _release = found.build > build ? found : null;
      }
    } on FormatException {
      if (asked) _failure = UpdateFailure.damaged;
    } on Exception {
      if (asked) _failure = UpdateFailure.unreachable;
    }
    // Another site meanwhile: what the first one said is worth nothing.
    if (site != _server) {
      _release = null;
      _status = UpdateStatus.idle;
      return check(asked: asked);
    }
    _tell(_release != null
        ? UpdateStatus.available
        : _failure == null
            ? UpdateStatus.current
            : UpdateStatus.idle);
  }

  Future<void> download() async {
    final (site, release) = (_server, _release);
    if (site == null || release == null || _status != UpdateStatus.available) return;
    _failure = null;
    _progress = 0;
    _tell(UpdateStatus.downloading);
    try {
      await _bring(site, release);
      await installer.prepare();
      return _tell(UpdateStatus.ready);
    } on FormatException {
      _failure = UpdateFailure.damaged;
    } on FileSystemException {
      _failure = UpdateFailure.folder;
    } on Exception {
      _failure = UpdateFailure.unreachable;
    }
    _tell(UpdateStatus.available);
  }

  Future<void> _bring(Uri site, Release release) async {
    final file = installer.package;
    await file.parent.create(recursive: true);
    final answer = await _client
        .send(http.Request('GET', site.resolve('/versions/${release.file}')))
        .timeout(_patience);
    if (answer.statusCode != 200) throw const HttpException('package');
    final sink = file.openWrite();
    var received = 0;
    try {
      await for (final piece in answer.stream.timeout(_patience)) {
        received += piece.length;
        if (received > release.size) throw const FormatException('size');
        sink.add(piece);
        final progress = received / release.size;
        if (progress - _progress >= 0.01) {
          _progress = progress;
          _tell(UpdateStatus.downloading);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    if (received != release.size ||
        await fingerprintOf(file) != release.sha256) {
      throw const FormatException('fingerprint');
    }
  }

  /// True when the application must close for the new one to take over.
  Future<bool> install() async {
    if (_status != UpdateStatus.ready) return false;
    _failure = null;
    try {
      return await installer.install();
    } on InstallNotAllowed {
      _failure = UpdateFailure.permission;
      _tell(UpdateStatus.ready);
      return false;
    } on Exception {
      _failure = UpdateFailure.install;
      _tell(UpdateStatus.available);
      return false;
    }
  }

  void _tell(UpdateStatus status) {
    _status = status;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _client.close();
    super.dispose();
  }
}
