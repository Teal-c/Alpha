import 'package:flutter_test/flutter_test.dart';
import 'package:alpha/core/guide/programme_days.dart';
import 'package:alpha/core/models/programme.dart';

void main() {
  Programme at(int day, int hour, String title) => Programme(
        guideId: 'a',
        title: title,
        start: DateTime(2026, 12, day, hour).toUtc(),
        stop: DateTime(2026, 12, day, hour + 1).toUtc(),
      );

  final list = ProgrammeDays([
    at(25, 9, 'a'), at(25, 20, 'b'),
    at(26, 9, 'c'), at(26, 20, 'd'), at(26, 22, 'e'),
    at(27, 9, 'f'),
  ]);
  final now = DateTime(2026, 12, 26, 20, 30).toUtc();

  test('each day has its line above its programmes', () {
    expect(
      list.lines.map((l) => l.programme?.title ?? '${l.day.day}'),
      ['25', 'a', 'b', '26', 'c', 'd', 'e', '27', 'f'],
    );
    expect(list.days, hasLength(3));
  });

  test('starts from what is on, or from what comes next', () {
    expect(list.at(now)?.title, 'd');
    expect(list.at(DateTime(2026, 12, 26, 21, 30).toUtc())?.title, 'e');
    expect(list.at(DateTime(2027).toUtc())?.title, 'f');
    expect(ProgrammeDays(const []).at(now), isNull);
  });

  test('goes back one programme or one day at a time', () {
    final live = list.at(now)!;
    expect(list.beside(live, -1)?.title, 'c');
    expect(list.beside(live, -3)?.title, 'a');
    expect(list.beside(live, -9)?.title, 'a');
    final yesterday = list.besideDay(live, -1, now)!;
    expect(yesterday.title, 'a');
    // Around the end, but not with the arrow kept down.
    expect(list.besideDay(yesterday, -1, now)?.start, list.firstOf(list.days.last, now)?.start);
    expect(list.besideDay(yesterday, -1, now, held: true), isNull);
    expect(list.beside(list.programmes.last, 1)?.title, 'a');
    expect(list.besideDay(yesterday, 1, now)?.title, 'd');
  });

  test('finds the same programme in a guide read again', () {
    expect(list.lineOf(at(26, 9, 'c')), 4);
    expect(list.lineOf(null), -1);
  });
}
