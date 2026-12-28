import 'dart:async';

import 'models/video_title.dart';
import 'sources/source_exception.dart';
import 'storage/title_cache.dart';

/// The pages of the films and of the series: from the memory, then from the
/// disk, then from their source.
class TitleSheets {
  TitleSheets(this._cache, this._ask);

  /// A series gets new episodes, a film hardly changes.
  static const _seriesAge = Duration(hours: 1);
  static const _filmAge = Duration(days: 30);

  /// Ahead of time, nobody waits: once a day is enough.
  static const _aheadAge = Duration(hours: 24);
  static const _mostAhead = 40;
  static const _pause = Duration(seconds: 2);

  /// Staying on a poster, instead of passing over it.
  static const _glance = Duration(milliseconds: 400);

  final TitleCache _cache;
  final Future<TitleDetails> Function(VideoTitle title) _ask;
  final _known = <String, SavedSheet>{};
  final _asking = <String, Future<TitleDetails>>{};
  Timer? _next;
  Timer? _glanced;
  bool _closed = false;

  /// Only what is in the memory.
  TitleDetails? operator [](String key) => _known[key]?.details;

  Future<TitleDetails?> known(VideoTitle title) async {
    final key = title.key;
    if (!_known.containsKey(key)) {
      final saved = await _cache.loadSheet(key);
      if (saved != null) _known.putIfAbsent(key, () => saved);
    }
    return _known[key]?.details;
  }

  Future<TitleDetails> of(VideoTitle title) async =>
      await known(title) ?? await ask(title);

  bool isOld(VideoTitle title) => _isOlder(
        title,
        title.kind == TitleKind.series ? _seriesAge : _filmAge,
      );

  bool _isOlder(VideoTitle title, Duration age) {
    final saved = _known[title.key];
    return saved == null || DateTime.now().difference(saved.time).abs() > age;
  }

  /// Asked once, even when it is wanted twice at the same time.
  Future<TitleDetails> ask(VideoTitle title) =>
      _asking[title.key] ??= _askNow(title).whenComplete(() {
        _asking.remove(title.key);
      });

  Future<TitleDetails> _askNow(VideoTitle title) async {
    final details = await _ask(title);
    final sheet = (time: DateTime.now(), details: details);
    _known[title.key] = sheet;
    if (!_closed) _cache.saveSheet(title.key, sheet);
    return details;
  }

  /// The person is on [title] and may open it. Null when they left.
  void glance(VideoTitle? title) {
    _glanced?.cancel();
    if (title == null || _closed) return;
    _glanced = Timer(_glance, () async {
      if (await known(title) != null || _closed) return;
      try {
        await ask(title);
      } on SourceException {
        // Its page will ask again, and say it.
      }
    });
  }

  /// Gets the pages of [titles] ready, one at a time and slowly: the server
  /// must not take it for an attack. [onReady] is told once all are read.
  void prepare(Iterable<VideoTitle> titles, void Function() onReady) {
    final left = titles.take(_mostAhead).toList();
    _next?.cancel();
    Future<void> step() async {
      while (left.isNotEmpty && !_closed) {
        final title = left.removeAt(0);
        await known(title);
        final age = title.kind == TitleKind.series ? _aheadAge : _filmAge;
        if (_closed || !_isOlder(title, age)) continue;
        try {
          await ask(title);
        } on SourceException catch (error) {
          // It does not answer: another day. A single title may be gone.
          if (error.failure == SourceFailure.unreachable) return;
        }
        if (!_closed) _next = Timer(_pause, step);
        return;
      }
      if (!_closed) onReady();
    }

    _next = Timer(_pause, step);
  }

  void close() {
    _closed = true;
    _next?.cancel();
    _glanced?.cancel();
  }
}
