import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum DnsType {
  v4(1, 4),
  v6(28, 16);

  const DnsType(this.code, this.size);
  final int code;

  /// Bytes in an address.
  final int size;
}

enum DnsOutcome { found, unknownName, refused }

typedef DnsAnswer = ({
  DnsOutcome outcome,
  List<InternetAddress> addresses,
  Duration life,
});

const _headerSize = 12;
const _internet = 1;
const _nameError = 3;

/// A question about [host], as in RFC 1035. Throws a [FormatException] for a
/// name that cannot be asked.
Uint8List writeQuestion(String host, DnsType type, int id) {
  final bytes = BytesBuilder()
    // One question, and the server looks everywhere for the answer.
    ..add([id >> 8, id & 0xff, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]);
  final name = host.endsWith('.') ? host.substring(0, host.length - 1) : host;
  for (final part in name.split('.')) {
    final label = ascii.encode(part);
    if (label.isEmpty || label.length > 63) throw const FormatException();
    bytes
      ..addByte(label.length)
      ..add(label);
  }
  bytes.add([0, 0, type.code, 0, _internet]);
  return bytes.toBytes();
}

/// Throws a [FormatException] when [bytes] do not answer [question].
DnsAnswer readAnswer(Uint8List bytes, Uint8List question, DnsType type) {
  try {
    return _read(bytes, question, type);
  } on RangeError {
    throw const FormatException();
  }
}

DnsAnswer _read(Uint8List bytes, Uint8List question, DnsType type) {
  final data = ByteData.sublistView(bytes);
  final isAnswer = bytes[2] & 0x80 != 0;
  if (!isAnswer || bytes[0] != question[0] || bytes[1] != question[1]) {
    throw const FormatException();
  }
  final code = bytes[3] & 0x0f;
  if (code != 0) {
    return (
      outcome:
          code == _nameError ? DnsOutcome.unknownName : DnsOutcome.refused,
      addresses: const [],
      life: Duration.zero,
    );
  }
  // It says again what was asked.
  for (var i = _headerSize; i < question.length; i++) {
    if (bytes[i] != question[i]) throw const FormatException();
  }
  final addresses = <InternetAddress>[];
  int? seconds;
  var at = question.length;
  for (var left = data.getUint16(6); left > 0; left--) {
    at = _afterName(bytes, at);
    final kind = data.getUint16(at);
    final life = data.getUint32(at + 4);
    final size = data.getUint16(at + 8);
    at += 10;
    // The other lines say under which other name the address is.
    if (kind == type.code && size == type.size) {
      addresses.add(
        InternetAddress.fromRawAddress(bytes.sublist(at, at + size)),
      );
      if (seconds == null || life < seconds) seconds = life;
    }
    at += size;
  }
  return (
    outcome: addresses.isEmpty ? DnsOutcome.unknownName : DnsOutcome.found,
    addresses: addresses,
    life: Duration(seconds: seconds ?? 0),
  );
}

int _afterName(Uint8List bytes, int from) {
  var at = from;
  while (true) {
    final length = bytes[at];
    if (length == 0) return at + 1;
    // The rest of the name is elsewhere in the message.
    if (length & 0xc0 != 0) return at + 2;
    at += length + 1;
  }
}
