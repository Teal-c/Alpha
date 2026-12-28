import 'package:alpha/core/sync/site_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only the origin of what was typed counts', () {
    for (final (typed, site) in [
      ('alpha.exemple.org', 'https://alpha.exemple.org'),
      (' https://alpha.exemple.org/espace#profils ', 'https://alpha.exemple.org'),
      ('alpha.exemple.org:8443', 'https://alpha.exemple.org:8443'),
      ('192.168.1.10:3000', 'http://192.168.1.10:3000'),
      ('http://serveur.local', 'http://serveur.local'),
      ('localhost:3000', 'http://localhost:3000'),
      ('https://192.168.1.10', 'https://192.168.1.10'),
    ]) {
      expect('${siteIn(typed)}', site, reason: typed);
    }
  });

  test('nothing goes in the clear outside of the house', () {
    for (final typed in [
      '',
      'mon site',
      'http://alpha.exemple.org',
      'http://8.8.8.8',
      'ftp://alpha.exemple.org',
      'https://moi:secret@alpha.exemple.org',
      'https://',
    ]) {
      expect(siteIn(typed), isNull, reason: typed);
    }
  });
}
