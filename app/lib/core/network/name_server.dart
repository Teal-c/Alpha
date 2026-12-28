import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'dns_authorities.dart';
import 'dns_message.dart';

/// What the account keeps when the person wants the DNS of each device.
const deviceDns = 'device';

/// The primary DNS, then the secondary one, in what the account keeps:
/// "cloudflare", or "cloudflare,fdn". Empty for the DNS of the device. What
/// only a newer version knows is left out. The same rules are on the site:
/// site/web/dns.js.
List<String> dnsIn(String? choice) => {
      for (final name in (choice ?? '').split(','))
        if (NameServer.of(name) != null) name,
    }.take(2).toList();

/// The other way round. The same DNS twice counts once.
String dnsChoice(List<String> names) =>
    names.isEmpty ? deviceDns : names.toSet().join(',');

enum DnsFailure { silent, refused, untrusted }

class DnsException implements Exception {
  const DnsException(this.failure);
  final DnsFailure failure;
}

/// Gives the addresses of the servers. The questions are encrypted for the
/// services known here (DNS over TLS), not for an address typed by the person:
/// a box at home rarely can.
///
/// Quad9 left France on 2026-11-24 and refuses every question from there: only
/// of use elsewhere, or with another DNS behind it. Mullvad is not here: it
/// closed its public DNS on 2026-11-02.
class NameServer {
  const NameServer._(this._addresses);

  static const services = {
    'cloudflare': NameServer._({
      '1.1.1.1': 'cloudflare-dns.com',
      '1.0.0.1': 'cloudflare-dns.com',
    }),
    'google': NameServer._({
      '8.8.8.8': 'dns.google',
      '8.8.4.4': 'dns.google',
    }),
    'fdn': NameServer._({
      '80.67.169.12': 'ns0.fdn.fr',
      '80.67.169.40': 'ns1.fdn.fr',
    }),
    'quad9': NameServer._({
      '9.9.9.9': 'dns.quad9.net',
      '149.112.112.112': 'dns.quad9.net',
    }),
  };

  /// Null for the DNS of the device, also when a newer version wrote a choice
  /// that this one does not know.
  static NameServer? of(String name) =>
      services[name] ?? (isAddress(name) ? NameServer._({name: null}) : null);

  static bool isAddress(String text) => InternetAddress.tryParse(text) != null;

  static const _patience = Duration(seconds: 2);
  static const _securePort = 853;
  static const _plainPort = 53;
  static final _random = Random.secure();

  /// With the name in its certificate, or null when it does not encrypt.
  final Map<String, String?> _addresses;

  /// Throws a [DnsException], once every address was tried.
  Future<DnsAnswer> ask(String host, DnsType type) async {
    final question = writeQuestion(host, type, _random.nextInt(1 << 16));
    var failure = DnsFailure.silent;
    for (final MapEntry(key: address, value: certified) in _addresses.entries) {
      try {
        final bytes = await (certified == null
            ? _askPlainly(address, question)
            : _askSecurely(address, certified, question));
        final answer = readAnswer(bytes, question, type);
        if (answer.outcome != DnsOutcome.refused) return answer;
        failure = DnsFailure.refused;
      } on TlsException {
        failure = DnsFailure.untrusted;
      } on SocketException {
        // The next one.
      } on TimeoutException {
        // The next one.
      } on FormatException {
        // Something else answers there.
      }
    }
    throw DnsException(failure);
  }

  Future<Uint8List> _askSecurely(
    String address,
    String certified,
    Uint8List question,
  ) async {
    var open = await Socket.connect(address, _securePort, timeout: _patience);
    try {
      final socket = open = await SecureSocket.secure(
        open,
        host: certified,
        context: dnsAuthorities,
      ).timeout(_patience);
      // Each message comes after its length.
      socket.add([question.length >> 8, question.length & 0xff, ...question]);
      final received = BytesBuilder();
      await for (final part in socket.timeout(_patience)) {
        received.add(part);
        if (received.length < 2) continue;
        final all = received.toBytes();
        final end = 2 + (all[0] << 8 | all[1]);
        if (all.length >= end) return all.sublist(2, end);
      }
      throw const FormatException();
    } finally {
      open.destroy();
    }
  }

  Future<Uint8List> _askPlainly(String address, Uint8List question) async {
    final server = InternetAddress(address);
    final socket = await RawDatagramSocket.bind(
      server.type == InternetAddressType.IPv6
          ? InternetAddress.anyIPv6
          : InternetAddress.anyIPv4,
      0,
    );
    void send() => socket.send(question, server, _plainPort);
    // A question may be lost on its way.
    final again = Timer(_patience ~/ 2, send);
    try {
      send();
      await for (final event in socket.timeout(_patience)) {
        if (event != RawSocketEvent.read) continue;
        final received = socket.receive();
        if (received != null && received.address == server) return received.data;
      }
      throw const FormatException();
    } finally {
      again.cancel();
      socket.close();
    }
  }
}
