import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/title_facts.dart';
import '../models/video_title.dart';
import 'vault.dart';

/// [stranger]: something answers there, but it is no site of Alpha.
enum AccountFailure { unreachable, stranger, refused, tooMany, expired }

class AccountException implements Exception {
  const AccountException(this.failure);
  final AccountFailure failure;
}

typedef StoredItem = ({SealedItem item, int at});
typedef PlayingDevice = ({
  int session,
  String device,
  SealedItem item,
  int since,
  int age,
});
typedef PlayingAnswer = ({
  String? taken,
  int? since,
  List<PlayingDevice> others,
});
typedef ItemPage = ({int rev, bool more, int now, List<StoredItem> items});

/// The account service, as described in site/src/api.ts.
class AccountClient {
  AccountClient(this.server, {http.Client? client})
      : _client = client ?? http.Client();

  static const _patience = Duration(seconds: 20);

  /// The service keeps some calls for 20 seconds before it answers.
  static const _longPatience = Duration(seconds: 35);

  final Uri server;
  final http.Client _client;

  /// Before anything is sent to an address that a person typed. Throws an
  /// [AccountException] when no site of Alpha answers there.
  Future<void> recognise() async {
    final http.Response response;
    try {
      response = await _client.get(server.resolve('/healthz')).timeout(_patience);
    } on Exception {
      throw const AccountException(AccountFailure.unreachable);
    }
    // The site is there, but down: its proxy answers.
    if (response.statusCode >= 500) {
      throw const AccountException(AccountFailure.unreachable);
    }
    try {
      if ((jsonDecode(response.body) as Map)['service'] == 'alpha') return;
    } on Object {
      // Another site.
    }
    throw const AccountException(AccountFailure.stranger);
  }

  Future<({String salt, int iterations})> salt(String email) async {
    final body = await _post('/api/salt', {'email': email});
    return (
      salt: body['salt'] as String,
      iterations: body['iterations'] as int,
    );
  }

  Future<({String token, String wrappedKey})> signIn(
    String email,
    String authKey,
    String device,
  ) async {
    final body = await _post('/api/login', {
      'email': email,
      'authKey': authKey,
      'device': device,
    });
    return (
      token: body['token'] as String,
      wrappedKey: body['wrappedKey'] as String,
    );
  }

  Future<void> signOut(String token) => _post('/api/logout', {}, token);

  /// With [wait], answers at the next change when nothing is new yet.
  Future<ItemPage> items(String token, int since, {bool wait = false}) async {
    final body = await _send(
      () => _client.get(
        server.resolve('/api/items?since=$since${wait ? '&wait=1' : ''}'),
        headers: _signed(token),
      ),
      wait ? _longPatience : _patience,
    );
    return (
      rev: body['rev'] as int,
      more: body['more'] as bool,
      now: body['now'] as int,
      items: [
        for (final entry in body['items'] as List)
          (
            item: (
              id: (entry as Map)['id'] as String,
              data: entry['data'] as String,
            ),
            at: entry['at'] as int,
          ),
      ],
    );
  }

  Future<void> push(String token, List<StoredItem> items) => _post(
        '/api/items',
        {
          'items': [
            for (final (:item, :at) in items)
              {'id': item.id, 'data': item.data, 'at': at},
          ],
        },
        token,
      );

  /// What the other devices of the account play.
  Future<List<PlayingDevice>> playing(String token) async => _devices(
        await _send(() => _client.get(
              server.resolve('/api/playing'),
              headers: _signed(token),
            )),
      );

  /// Tells what plays here, nothing when [what] is null. With [take], stops
  /// these devices. With [wait], answers when another device takes over.
  Future<PlayingAnswer> report(
    String token,
    SealedItem? what, {
    List<int>? take,
    bool wait = false,
  }) async {
    final body = await _post(
      '/api/playing',
      {
        'what': what == null ? null : {'id': what.id, 'data': what.data},
        'take': take,
        'wait': wait,
      },
      token,
      _longPatience,
    );
    return (
      taken: body['taken'] as String?,
      since: body['since'] as int?,
      others: _devices(body),
    );
  }

  /// What TMDB says of the title [id].
  Future<TitleFacts> title(String token, TitleKind kind, int id) async {
    final body = await _post(
      '/api/title',
      {'kind': kind.name, 'id': id},
      token,
    );
    return switch (body['title']) {
      final Map<Object?, Object?> title => TitleFacts.fromJson(title),
      _ => TitleFacts.none,
    };
  }

  static List<PlayingDevice> _devices(Map<String, Object?> body) => [
        for (final entry in body['others'] as List? ?? const [])
          (
            session: (entry as Map)['session'] as int,
            device: entry['device'] as String,
            item: (id: entry['id'] as String, data: entry['data'] as String),
            since: entry['since'] as int,
            age: entry['age'] as int,
          ),
      ];

  Map<String, String> _signed(String? token) =>
      {if (token != null) 'Authorization': 'Bearer $token'};

  Future<Map<String, Object?>> _post(
    String path,
    Map<String, Object?> value, [
    String? token,
    Duration patience = _patience,
  ]) =>
      _send(
        () => _client.post(
          server.resolve(path),
          headers: {'Content-Type': 'application/json', ..._signed(token)},
          body: jsonEncode(value),
        ),
        patience,
      );

  Future<Map<String, Object?>> _send(
    Future<http.Response> Function() ask, [
    Duration patience = _patience,
  ]) async {
    final http.Response response;
    try {
      response = await ask().timeout(patience);
    } on Exception {
      throw const AccountException(AccountFailure.unreachable);
    }
    switch (response.statusCode) {
      case 200:
        try {
          return (jsonDecode(response.body) as Map).cast<String, Object?>();
        } on Object {
          // A page of the network in between, not our service.
          throw const AccountException(AccountFailure.unreachable);
        }
      case 401:
        throw const AccountException(AccountFailure.expired);
      case 400 || 403:
        throw const AccountException(AccountFailure.refused);
      case 429:
        throw const AccountException(AccountFailure.tooMany);
      default:
        throw const AccountException(AccountFailure.unreachable);
    }
  }

  void close() => _client.close();
}
