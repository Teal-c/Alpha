import 'dart:async';

import '../models/library_channel.dart';
import '../models/programme.dart';
import '../models/source.dart';
import '../sources/source_exception.dart';
import '../sources/xtream_client.dart';
import 'guide.dart';

/// The programmes of one channel, asked for by its number.
typedef ProgrammesLoader = Future<List<Programme>> Function(
  Source source,
  LibraryChannel item,
);

Future<List<Programme>> loadProgrammes(
  Source source,
  LibraryChannel item,
) async {
  final client = XtreamClient(
    XtreamAccount(
      server: source.location,
      username: source.username,
      password: source.password,
    ),
  );
  try {
    return await client.programmes(item.channel);
  } finally {
    client.close();
  }
}

/// The guide of a server leaves channels out, which the same server knows when
/// asked for them alone. Only those on the screen are asked, one at a time,
/// the last one seen first: the person has often gone past the others.
class MissingProgrammes {
  MissingProgrammes(this._load, {required this.sourceOf, required this.onFound});

  static const _pause = Duration(milliseconds: 400);
  static const _again = Duration(hours: 3);
  static const _rest = Duration(minutes: 5);
  static const _most = 30;

  final ProgrammesLoader _load;
  final Source? Function(String id) sourceOf;

  /// Told each time a channel got its programmes.
  final void Function(LibraryChannel item) onFound;

  final _waiting = <LibraryChannel>[];
  final _asked = <String, DateTime>{};
  final _found = <String, (LibraryChannel, List<Programme>)>{};
  Timer? _next;
  bool _busy = false;
  bool _closed = false;

  /// Says nothing at once: called while a page is being built.
  void want(LibraryChannel item) {
    final asked = _asked[item.key];
    if (_closed ||
        !item.channel.id.startsWith(xtreamPrefix) ||
        (asked != null && DateTime.now().difference(asked) < _again)) {
      return;
    }
    _waiting
      ..removeWhere((other) => other.key == item.key)
      ..add(item);
    if (_waiting.length > _most) _waiting.removeAt(0);
    if (!_busy) _next ??= Timer(_pause, _step);
  }

  Future<void> _step() async {
    _next = null;
    if (_waiting.isEmpty || _closed) return;
    final item = _waiting.removeLast();
    final source = sourceOf(item.sourceId);
    var pause = _pause;
    if (source != null && source.kind == SourceKind.xtream) {
      _busy = true;
      _asked[item.key] = DateTime.now();
      try {
        final programmes = await _load(source, item);
        if (_closed) return;
        if (programmes.isNotEmpty) {
          _found[item.key] = (item, programmes);
          onFound(item);
        }
      } on SourceException catch (error) {
        // It does not answer: left alone for a while.
        if (error.failure == SourceFailure.unreachable) {
          _asked.remove(item.key);
          pause = _rest;
        }
      } finally {
        _busy = false;
      }
    }
    if (_waiting.isNotEmpty && !_closed) _next = Timer(pause, _step);
  }

  /// Puts what was found in [guide], where it still lacks.
  void fill(Guide guide, Duration Function(String sourceId) offsetOf) {
    for (final (item, programmes) in _found.values) {
      guide.fill(item, programmes, offsetOf(item.sourceId));
    }
  }

  void close() {
    _closed = true;
    _next?.cancel();
  }
}
