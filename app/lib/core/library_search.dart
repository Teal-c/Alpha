import 'package:flutter/foundation.dart';

import 'library.dart';
import 'models/programme.dart';
import 'search.dart';
import 'sources/catchup_url.dart';

typedef FoundProgramme = ({LibraryChannel item, Programme programme});

/// Searches channels, then programmes on air, to come or to watch again.
class LibrarySearch extends ChangeNotifier {
  LibrarySearch(this._library);

  static const _most = 80;
  static const _slice = Duration(milliseconds: 6);

  final Library _library;
  List<LibraryChannel> channels = [];
  List<FoundProgramme> programmes = [];
  bool busy = false;
  String text = '';
  int _run = 0;
  bool _closed = false;

  Future<void> find(String value) async {
    final run = ++_run;
    text = value.trim();
    final query = fold(text);
    channels = query.isEmpty
        ? []
        : _library.shown
            .where((c) => matches(c.searchText, query))
            .take(_most)
            .toList();
    programmes = [];
    busy = query.length > 1;
    notifyListeners();
    if (!busy) return;

    // Thousands of titles: give the hand back to the interface regularly.
    final found = <FoundProgramme>[];
    final now = DateTime.now().toUtc();
    final watch = Stopwatch()..start();
    for (final item in _library.shown) {
      for (final programme in _library.guide.of(item)) {
        final wanted = programme.stop.isAfter(now) ||
            canReplay(item.channel, programme, now);
        if (wanted && matches(fold(programme.title), query)) {
          found.add((item: item, programme: programme));
        }
        if (watch.elapsed < _slice) continue;
        await Future<void>.delayed(Duration.zero);
        if (run != _run || _closed) return;
        watch.reset();
      }
    }
    // The nearest in time first, whether past or to come.
    int gap(FoundProgramme f) => f.programme.isOnAirAt(now)
        ? 0
        : f.programme.start.difference(now).inSeconds.abs();
    found.sort((a, b) => gap(a).compareTo(gap(b)));
    programmes = found.take(_most).toList();
    busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}
