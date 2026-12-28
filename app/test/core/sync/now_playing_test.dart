import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/models/video_title.dart';
import 'package:alpha/core/sync/now_playing.dart';

void main() {
  test('an episode crosses over with its place, never its address', () {
    final video = Feature(
      key: 's/episode:12',
      title: VideoTitle(
        sourceId: 's', id: '3', kind: TitleKind.series, name: 'Régie',
      ),
      episode: const Episode(id: '12', season: 1, number: 2, name: 'B'),
      url: Uri.parse('http://example.test/series/demo/secret/12.mp4'),
    );
    final text = jsonEncode(NowPlaying.video(
      video,
      at: const Duration(minutes: 7),
      paused: false,
    ).toJson());
    expect(text, isNot(contains('secret')));
    final there = Elsewhere(
      session: 1,
      device: 'Salon',
      what: NowPlaying.fromJson(
        (jsonDecode(text) as Map).cast<String, Object?>(),
      ),
      since: 0,
      age: const Duration(seconds: 15),
    );
    expect(there.what.name, 'Régie, S1 É2');
    expect(there.what.title!.key, 's/series:3');
    expect(there.what.episode!.id, '12');
    expect(there.at, const Duration(minutes: 7, seconds: 15));
  });
}
