import 'dart:async';

import 'models/title_facts.dart';
import 'models/video_title.dart';
import 'storage/facts_cache.dart';

/// Null when it could not be asked.
typedef AskFacts = Future<TitleFacts?> Function(TitleKind kind, int id);

/// What TMDB says of the titles: from the memory, then from the disk, then
/// from the account service. Never needed: without it, a title keeps what its
/// source says.
class TitleFactsBook {
  TitleFactsBook(this._cache);

  /// New trailers come before a film, and with each season.
  static const _age = Duration(days: 7);

  /// Staying on a poster, instead of passing over it.
  static const _glance = Duration(milliseconds: 400);

  final FactsCache _cache;
  final _known = <String, SavedFacts>{};
  final _asking = <String, Future<TitleFacts?>>{};
  Timer? _glanced;
  bool _tidied = false;
  bool _closed = false;

  /// Given once the account is there.
  AskFacts? ask;

  static String _keyOf(VideoTitle title) => '${title.kind.name}/${title.tmdbId}';

  Future<TitleFacts?> known(VideoTitle title) async {
    if (title.tmdbId == 0) return null;
    final key = _keyOf(title);
    if (!_known.containsKey(key)) {
      final saved = await _cache.load(title.kind, title.tmdbId);
      if (saved != null) _known.putIfAbsent(key, () => saved);
    }
    return _known[key]?.facts;
  }

  /// As they are now, or null when they are recent enough or cannot be asked.
  Future<TitleFacts?> renewed(VideoTitle title) async {
    if (title.tmdbId == 0 || _closed) return null;
    await known(title);
    final key = _keyOf(title);
    final saved = _known[key];
    if (saved != null &&
        DateTime.now().difference(saved.time).abs() < _age) {
      return null;
    }
    // Asked once, even when it is wanted twice at the same time.
    return _asking[key] ??= _askNow(title, key).whenComplete(() {
      _asking.remove(key);
    });
  }

  Future<TitleFacts?> _askNow(VideoTitle title, String key) async {
    final facts = await ask?.call(title.kind, title.tmdbId);
    if (facts == null || _closed) return null;
    final saved = (time: DateTime.now(), facts: facts);
    _known[key] = saved;
    _cache.save(title.kind, title.tmdbId, saved);
    if (!_tidied) {
      _tidied = true;
      _cache.tidy();
    }
    return facts;
  }

  /// The person is on [title] and may open it. Null when they left.
  void glance(VideoTitle? title) {
    _glanced?.cancel();
    if (title == null || _closed) return;
    _glanced = Timer(_glance, () => unawaited(renewed(title)));
  }

  void close() {
    _closed = true;
    _glanced?.cancel();
  }
}
