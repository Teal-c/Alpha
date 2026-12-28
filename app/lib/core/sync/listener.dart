import 'dart:async';

import 'account_client.dart';

/// Hears of the changes of the account as they come: one call waits at the
/// service, answered at the next change, then asked again.
class ChangeListener {
  ChangeListener({
    required this._isOpen,
    required this._ask,
    required this._sync,
  });

  /// Between two news, whatever happens: two devices that would answer each
  /// other for ever must not do it at full speed.
  static const _breath = Duration(seconds: 1);

  /// A service that waits never says "nothing new" sooner.
  static const _patient = Duration(seconds: 5);

  /// How often a service that does not wait, older than this, is asked.
  static const _slow = Duration(minutes: 1);
  static const _retry = Duration(seconds: 5);

  /// False once signed out: nobody to ask any more.
  final bool Function() _isOpen;

  /// Waits for something new and says whether there is.
  final Future<bool> Function() _ask;

  /// Takes the news, and sends what waited. False when it did not work.
  final Future<bool> Function() _sync;

  /// Each start or stop is a new turn: late answers do not count.
  int _turn = 0;

  void start() => unawaited(_listen(++_turn));

  void stop() => _turn++;

  Future<void> _listen(int turn) async {
    var retry = _retry;
    var lost = false;
    while (turn == _turn && _isOpen()) {
      final clock = Stopwatch()..start();
      var rest = Duration.zero;
      try {
        // Back after a cut: what waited here leaves before anything else.
        final news = lost || await _ask();
        if (turn != _turn) return;
        if (news) {
          lost = !await _sync();
          rest = _breath;
        } else if (clock.elapsed < _patient) {
          rest = _slow;
        }
      } on AccountException catch (error) {
        if (turn != _turn) return;
        lost = true;
        // Says so to the person.
        if (error.failure == AccountFailure.expired) await _sync();
      }
      if (lost) {
        rest = retry;
        retry = retry * 2 > _slow ? _slow : retry * 2;
      } else {
        retry = _retry;
      }
      if (rest > Duration.zero) await Future<void>.delayed(rest);
    }
  }
}
