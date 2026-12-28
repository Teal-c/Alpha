import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'dns_message.dart';
import 'name_server.dart';

typedef DnsCheck = ({Duration time, DnsFailure? failure});

/// One of the DNS chosen by the person, and how it goes.
class _Chosen {
  _Chosen(this.name) : server = NameServer.of(name)!;

  final String name;
  final NameServer server;
  DnsFailure? failure;
  DateTime? restsUntil;

  bool get rests => restsUntil?.isAfter(DateTime.now()) ?? false;
}

/// Finds the servers with the DNS chosen by the person: the primary one, then
/// the secondary one when it fails. The device comes last: a DNS out of order
/// must not stop the television.
class Resolver extends ChangeNotifier {
  /// Before a DNS that failed is asked again.
  static const _rest = Duration(minutes: 1);
  static const _leastKept = Duration(minutes: 1);
  static const _mostKept = Duration(hours: 1);
  static const _devicePatience = Duration(seconds: 5);

  String? _choice;
  List<_Chosen> _servers = const [];
  final _known = <String, ({List<InternetAddress> addresses, DateTime until})>{};
  final _asked = <String, Future<List<InternetAddress>?>>{};

  /// As the account keeps it.
  String? get choice => _choice;

  /// The primary DNS, then the secondary one. Empty for that of the device.
  List<String> get names => [for (final one in _servers) one.name];

  /// Why the DNS at [place] in [names] is left aside, or null.
  DnsFailure? failureOf(int place) => _servers.elementAtOrNull(place)?.failure;

  void follow(String? choice) {
    if (choice == _choice) return;
    _choice = choice;
    _servers = [for (final name in dnsIn(choice)) _Chosen(name)];
    _known.clear();
    _asked.clear();
    notifyListeners();
  }

  /// Null when the device must find [host] by itself.
  Future<List<InternetAddress>?> find(String host) async {
    // A name without a dot only exists at home.
    if (_servers.isEmpty ||
        !host.contains('.') ||
        NameServer.isAddress(host)) {
      return null;
    }
    final now = DateTime.now();
    if (_known[host] case final known? when known.until.isAfter(now)) {
      return known.addresses;
    }
    if (_servers.every((one) => one.rests)) return null;
    return _asked[host] ??= _ask(host).whenComplete(() {
      _asked.remove(host);
    });
  }

  /// Nothing answers at the addresses found for [host].
  void forget(String host) => _known.remove(host);

  Future<List<InternetAddress>?> _ask(String host) async {
    final servers = _servers;
    for (final one in servers) {
      if (one.rests) continue;
      try {
        final answer = await _addressesOf(one.server, host);
        // Another choice was made meanwhile.
        if (!identical(servers, _servers)) return null;
        _tell(one, null);
        // The device may know it: a server at home, for instance.
        if (answer.outcome != DnsOutcome.found) return null;
        return _keep(host, answer);
      } on DnsException catch (error) {
        if (!identical(servers, _servers)) return null;
        _tell(one, error.failure);
      } on FormatException {
        // Not a name for a DNS.
        return null;
      }
    }
    return null;
  }

  List<InternetAddress> _keep(String host, DnsAnswer answer) {
    final life = answer.life < _leastKept
        ? _leastKept
        : answer.life > _mostKept
            ? _mostKept
            : answer.life;
    _known[host] =
        (addresses: answer.addresses, until: DateTime.now().add(life));
    return answer.addresses;
  }

  static Future<DnsAnswer> _addressesOf(NameServer server, String host) async {
    final answer = await server.ask(host, DnsType.v4);
    return answer.outcome == DnsOutcome.found
        ? answer
        : server.ask(host, DnsType.v6);
  }

  void _tell(_Chosen one, DnsFailure? failure) {
    one.restsUntil = failure == null ? null : DateTime.now().add(_rest);
    if (failure == one.failure) return;
    one.failure = failure;
    notifyListeners();
  }

  /// Asks the DNS at [place] in [names] for [host] now, whatever is known, or
  /// that of the device when there is none.
  Future<DnsCheck> check(String host, [int place = 0]) async {
    final one = _servers.elementAtOrNull(place);
    final watch = Stopwatch()..start();
    DnsFailure? failure;
    try {
      if (one == null) {
        await InternetAddress.lookup(host).timeout(_devicePatience);
      } else {
        await _addressesOf(one.server, host);
      }
    } on DnsException catch (error) {
      failure = error.failure;
    } on SocketException {
      failure = DnsFailure.silent;
    } on TimeoutException {
      failure = DnsFailure.silent;
    }
    if (one != null && _servers.contains(one)) _tell(one, failure);
    return (time: watch.elapsed, failure: failure);
  }
}

/// One for the whole application.
final resolver = Resolver();
