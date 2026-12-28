import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:alpha/core/sources/source_exception.dart';
import 'package:alpha/core/sources/xtream_client.dart';

XtreamClient clientFor(Object? Function(String? action) answer) => XtreamClient(
      XtreamAccount(
        server: 'example.test:8080/',
        username: 'demo',
        password: 'p@ss/word',
      ),
      client: MockClient(
        (request) async => http.Response.bytes(
          utf8.encode(
            jsonEncode(answer(request.url.queryParameters['action'])),
          ),
          200,
        ),
      ),
    );

void main() {
  test('reads channels despite mixed types', () async {
    final client = clientFor((action) => switch (action) {
          'get_live_categories' => [
              {'category_id': '3', 'category_name': 'Démo'},
            ],
          _ => [
              {'stream_id': 42, 'name': 'Une', 'category_id': 3, 'num': '1'},
              {'stream_id': null, 'name': 'Cassée'},
            ],
        });
    final channel = (await client.liveChannels()).single;
    expect(channel.id, 'xtream:42');
    expect(channel.group, 'Démo');
    expect(channel.number, 1);
    expect(channel.streamUrl.pathSegments, ['live', 'demo', 'p@ss/word', '42.ts']);
  });

  test('reports refused credentials', () {
    final client = clientFor((_) => {
          'user_info': {'auth': 0},
        });
    expect(
      client.signIn(),
      throwsA(isA<SourceException>().having(
        (e) => e.failure,
        'failure',
        SourceFailure.badCredentials,
      )),
    );
  });

  test('never leaks the password in an error', () async {
    final client = XtreamClient(
      XtreamAccount(server: 'example.test', username: 'demo', password: 'hush'),
      client: MockClient(
        (request) async => throw http.ClientException('failed', request.url),
      ),
    );
    try {
      await client.signIn();
      fail('An error was expected');
    } on SourceException catch (error) {
      expect(error.toString(), isNot(contains('hush')));
    }
  });
}
