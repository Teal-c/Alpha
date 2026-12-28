import 'dart:async';

/// Tries again later, less and less often: a network that comes back is found
/// in seconds, a server that is down is left alone.
class Patience {
  static const _waits = [
    Duration(seconds: 3),
    Duration(seconds: 10),
    Duration(seconds: 30),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];

  Timer? _timer;
  int _tries = 0;

  void again(void Function() attempt) {
    _timer?.cancel();
    _timer = Timer(_waits[_tries], attempt);
    if (_tries < _waits.length - 1) _tries++;
  }

  /// From the shortest wait again.
  void reset() {
    _timer?.cancel();
    _tries = 0;
  }
}
