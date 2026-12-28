import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/sources/m3u_parser.dart';
import 'package:alpha/core/sources/source_exception.dart';

void main() {
  test('reads attributes, guide, headers and titles with commas', () {
    final playlist = parseM3u('''
\uFEFF#EXTM3U url-tvg="https://example.test/guide.xml.gz"
#EXTINF:-1 tvg-id="one.test" tvg-logo="https://example.test/1.svg" tvg-chno="7" group-title="Info, monde",Une, la chaîne
#EXTVLCOPT:http-user-agent=Test/1.0
https://example.test/1.m3u8
''');
    final channel = playlist.channels.single;
    expect(playlist.guideUrls.single.path, '/guide.xml.gz');
    expect(channel.name, 'Une, la chaîne');
    expect(channel.group, 'Info, monde');
    expect(channel.guideId, 'one.test');
    expect(channel.number, 7);
    expect(channel.headers, {'User-Agent': 'Test/1.0'});
  });

  test('keeps ids unique, and stable when the stream URL changes', () {
    String list(String token) => '#EXTM3U\n'
        '#EXTINF:-1,A\nhttps://example.test/a?t=$token\n'
        '#EXTINF:-1,A\nhttps://example.test/b?t=$token\n';
    final before = parseM3u(list('1')).channels.map((c) => c.id).toList();
    final after = parseM3u(list('2')).channels.map((c) => c.id).toList();
    expect(before.toSet(), hasLength(2));
    expect(after, before);
  });

  test('refuses a page that is not a playlist', () {
    expect(
      () => parseM3u('<html>Not found</html>'),
      throwsA(isA<SourceException>()),
    );
  });
}
