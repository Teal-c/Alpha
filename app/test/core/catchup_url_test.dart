import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/models/catchup.dart';
import 'package:alpha/core/models/channel.dart';
import 'package:alpha/core/models/programme.dart';
import 'package:alpha/core/sources/catchup_url.dart';

final now = DateTime.utc(2026, 12, 26, 20);
final programme = Programme(
  guideId: 'a',
  title: 'Essai',
  start: DateTime.utc(2026, 12, 26, 18),
  stop: DateTime.utc(2026, 12, 26, 19, 30),
);
final start = programme.start.millisecondsSinceEpoch ~/ 1000;

List<String> urls(String live, Catchup catchup) => [
      for (final url in catchupUrls(
        Channel(
          id: 'a',
          name: 'A',
          streamUrl: Uri.parse(live),
          catchup: catchup,
        ),
        programme,
        now,
      ))
        '$url',
    ];

void main() {
  test('asks an Xtream server in its own time, in every known way', () {
    expect(
      urls(
        'http://example.test/live/demo/pw/7.ts',
        const Catchup(
          mode: CatchupMode.xtream,
          days: 2,
          serverOffset: Duration(hours: 1),
        ),
      ),
      [
        'http://example.test/timeshift/demo/pw/90/2026-12-26:19-00/7.ts',
        'http://example.test/streaming/timeshift.php?username=demo'
            '&password=pw&stream=7&start=2026-12-26%3A19-00&duration=90',
        'http://example.test/timeshift/demo/pw/90/2026-12-26:19-00/7.m3u8',
      ],
    );
  });

  test('fills M3U templates', () {
    expect(
      urls(
        'http://example.test/a.m3u8',
        const Catchup(
          mode: CatchupMode.append,
          days: 2,
          template: r'?from=${start}&min={duration:60}&day={utc:Y-m-d}',
        ),
      ),
      ['http://example.test/a.m3u8?from=$start&min=90&day=2026-12-26'],
    );
  });

  test('offers replay only within the days kept', () {
    Channel channel(int days) => Channel(
          id: 'a',
          name: 'A',
          streamUrl: Uri.parse('http://example.test/a'),
          catchup: Catchup(mode: CatchupMode.shift, days: days),
        );
    expect(canReplay(channel(1), programme, now), isTrue);
    expect(
      canReplay(channel(1), programme, now.add(const Duration(days: 2))),
      isFalse,
    );
  });
}
