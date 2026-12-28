import 'dart:convert';

import 'shared_entries.dart';

/// What this device remembers of the account. Sealed on the disk.
class AccountFile {
  AccountFile({
    required this.server,
    required this.email,
    required this.token,
    required this.dataKey,
    this.rev = 0,
    this.joined = false,
    Map<EntryKey, String>? known,
    Map<EntryKey, Change>? waiting,
    Set<EntryKey>? aside,
  })  : known = known ?? {},
        waiting = waiting ?? {},
        aside = aside ?? {};

  /// In older files, the entries of the profiles were received, but not used:
  /// they must come again, not pass for things this device has removed.
  factory AccountFile.fromJson(Map<String, Object?> json) {
    final file = AccountFile._read(json);
    if (json['aside'] != null) return file;
    return file
      ..rev = 0
      ..known.removeWhere((key, _) => SharedEntries.isOfProfiles(key));
  }

  factory AccountFile._read(Map<String, Object?> json) => AccountFile(
        server: Uri.parse(json['server']! as String),
        email: json['email']! as String,
        token: json['token'] as String?,
        dataKey: base64.decode(json['dataKey']! as String),
        rev: json['rev']! as int,
        joined: json['joined']! as bool,
        known: {
          for (final item in json['known']! as List)
            if (item case [final String c, final String k, final String v])
              (collection: c, key: k): v,
        },
        waiting: {
          for (final item in json['waiting']! as List)
            if (item
                case [final String c, final String k, final v as String?, final int at])
              (collection: c, key: k): (value: v, at: at),
        },
        aside: {
          for (final item in json['aside'] as List? ?? const [])
            if (item case [final String c, final String k])
              (collection: c, key: k),
        },
      );

  /// The site that keeps this account.
  final Uri server;
  final String email;

  /// Null once the account has signed this device out.
  String? token;
  final List<int> dataKey;

  /// The last change received.
  int rev;

  /// False until the first complete exchange.
  bool joined;

  /// Milliseconds between the clock of the service and this one.
  int ahead = 0;

  /// The entries as the account has them, in JSON.
  final Map<EntryKey, String> known;

  /// Changes made here and not sent yet. A null value is a removal.
  final Map<EntryKey, Change> waiting;

  /// What changed in the profiles that are not open: their files take it when
  /// they open.
  final Set<EntryKey> aside;

  void rejoin() {
    rev = 0;
    joined = false;
    known.clear();
    waiting.clear();
    aside.clear();
  }

  Map<String, Object?> toJson() => {
        'server': '$server',
        'email': email,
        'token': token,
        'dataKey': base64.encode(dataKey),
        'rev': rev,
        'joined': joined,
        'known': [
          for (final MapEntry(:key, :value) in known.entries)
            [key.collection, key.key, value],
        ],
        'waiting': [
          for (final MapEntry(:key, :value) in waiting.entries)
            [key.collection, key.key, value.value, value.at],
        ],
        'aside': [for (final key in aside) [key.collection, key.key]],
      };
}

typedef Change = ({String? value, int at});
