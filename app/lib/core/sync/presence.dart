import 'dart:async';

import 'account_client.dart';
import 'now_playing.dart';
import 'vault.dart';

typedef OpenAccount = ({AccountClient client, String token, Vault vault});

/// Tells the account what this device plays, and hears when another takes
/// over. Without an account or the network, nothing here gets in the way.
class Presence {
  Presence(this._account, {required this.isLimited});

  static const _collection = 'playing';
  static const _askLimit = Duration(seconds: 2);
  static const _pause = Duration(seconds: 5);

  /// The account when it is open on this device.
  final OpenAccount? Function() _account;

  /// True for a source that plays on one device at a time.
  final bool Function(String sourceId) isLimited;

  /// Another device, whose name is given, goes on with this source.
  void Function(String device)? onTaken;

  /// Each change of what plays is a new turn: late answers do not count.
  int _turn = 0;
  bool _on = false;

  /// True until the service knows that something new began here.
  bool _begins = false;

  bool get available => _account() != null;

  /// What the other devices play. Empty when nobody answers in time.
  Future<List<Elsewhere>> others() async {
    final account = _account();
    if (account == null) return const [];
    try {
      final found =
          await account.client.playing(account.token).timeout(_askLimit);
      return await _open(account.vault, found);
    } on Exception {
      return const [];
    }
  }

  /// Stops the devices [sessions], and returns once they have.
  Future<void> stopOthers(List<int> sessions) async {
    final account = _account();
    if (account == null || sessions.isEmpty) return;
    try {
      await account.client.report(account.token, null, take: sessions);
    } on AccountException {
      // They will find out by themselves; the picture must not wait for that.
    }
  }

  /// Something plays, told again from time to time with [what].
  void playing(NowPlaying? Function() what) {
    if (!_on) _on = _begins = true;
    unawaited(_tell(++_turn, what));
  }

  Future<void> stopped() async {
    if (!_on) return;
    _on = false;
    _turn++;
    final account = _account();
    if (account == null) return;
    try {
      await account.client.report(account.token, null);
    } on AccountException {
      // The service forgets a silent device.
    }
  }

  Future<void> _tell(int turn, NowPlaying? Function() what) async {
    while (turn == _turn) {
      final account = _account();
      final now = what();
      if (account == null || now == null) {
        await Future<void>.delayed(_pause);
        continue;
      }
      try {
        final sealed = await account.vault.seal(_collection, '', now.toJson());
        if (turn != _turn) return;
        // The first call is short: once it is known, the next ones wait.
        final begins = _begins;
        final answer = await account.client.report(
          account.token,
          sealed,
          take: begins ? const [] : null,
          wait: !begins,
        );
        if (turn != _turn) return;
        _begins = false;
        final by = answer.taken ??
            _newer(answer.since, now, await _open(account.vault, answer.others));
        if (turn != _turn) return;
        if (by != null) return onTaken?.call(by);
      } on AccountException {
        await Future<void>.delayed(_pause);
      }
    }
  }

  /// A device that began later on the same source, while this one slept.
  String? _newer(int? since, NowPlaying mine, List<Elsewhere> others) =>
      others
          .where((o) =>
              isLimited(mine.sourceId) &&
              o.what.sourceId == mine.sourceId && o.since > (since ?? 0))
          .firstOrNull
          ?.device;

  static Future<List<Elsewhere>> _open(
    Vault vault,
    List<PlayingDevice> found,
  ) async {
    final opened = <Elsewhere>[];
    for (final one in found) {
      try {
        final value = (await vault.open(one.item)).value! as Map;
        opened.add(Elsewhere(
          session: one.session,
          device: one.device,
          what: NowPlaying.fromJson(value.cast<String, Object?>()),
          since: one.since,
          age: Duration(milliseconds: one.age),
        ));
      } on Object {
        // Told by a newer version.
        continue;
      }
    }
    return opened;
  }

  void dispose() {
    onTaken = null;
    _turn++;
  }
}
