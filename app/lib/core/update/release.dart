import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// Checks every version: the public half of cles/publication.pem, given by the
/// scripts that build. Empty, the application follows no version. Changing it
/// cuts every installed application from its updates.
const releaseKey = String.fromEnvironment('ALPHA_CLE');

/// A version published on the service, once its signature has been checked.
class Release {
  const Release({
    required this.version,
    required this.build,
    required this.file,
    required this.size,
    required this.sha256,
    this.notes = const [],
  });

  final String version;

  /// Always growing: the only thing compared.
  final int build;
  final String file;
  final int size;
  final String sha256;
  final List<String> notes;

  /// Throws a [FormatException] for anything not signed for [platform].
  static Future<Release> read(
    String sheet, {
    required String platform,
    String key = releaseKey,
  }) async {
    try {
      final outer = jsonDecode(sheet) as Map;
      final payload = outer['payload'] as String;
      final signed = await Ed25519().verify(
        utf8.encode(payload),
        signature: Signature(
          base64Decode(outer['signature'] as String),
          publicKey: SimplePublicKey(
            base64Url.decode(base64Url.normalize(key)),
            type: KeyPairType.ed25519,
          ),
        ),
      );
      if (!signed) throw const FormatException('signature');
      final inner = jsonDecode(payload) as Map;
      // A package for another system is signed too, but not for this one.
      if (inner['app'] != 'alpha' || inner['platform'] != platform) {
        throw const FormatException('platform');
      }
      return Release(
        version: inner['version'] as String,
        build: inner['build'] as int,
        file: inner['file'] as String,
        size: inner['size'] as int,
        sha256: inner['sha256'] as String,
        notes: (inner['notes'] as List).cast<String>(),
      );
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('sheet');
    }
  }
}
