import 'package:flutter_test/flutter_test.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/core/time/period.dart';

void main() {
  group('Конец дня в 04:00', () {
    const clock = GameClock();

    test('03:59 — ещё вчера, 04:00 — уже сегодня', () {
      expect(clock.dayOf(DateTime(2026, 5, 10, 3, 59)), Day(2026, 5, 9));
      expect(clock.dayOf(DateTime(2026, 5, 10, 4)), Day(2026, 5, 10));
      expect(clock.dayOf(DateTime(2026, 5, 10, 23, 59)), Day(2026, 5, 10));
    });

    test('ночь на 1 января относится к прошлому году', () {
      final day = clock.dayOf(DateTime(2027, 1, 1, 2));
      expect(day, Day(2026, 12, 31));
      expect(IsoWeek.of(day).key, '2026-W53');
      expect(YearMonth.of(day).key, '2026-12');
    });

    test('ночь на понедельник относится к прошлой неделе', () {
      final before = clock.dayOf(DateTime(2026, 12, 21, 3, 59));
      final after = clock.dayOf(DateTime(2026, 12, 21, 4));
      expect(IsoWeek.of(before).key, '2026-W51');
      expect(IsoWeek.of(after).key, '2026-W52');
    });

    test('ночь на 1 марта: високосный и обычный год', () {
      expect(clock.dayOf(DateTime(2028, 3, 1, 1)), Day(2028, 2, 29));
      expect(clock.dayOf(DateTime(2027, 3, 1, 1)), Day(2027, 2, 28));
    });

    test('остаток до конца дня', () {
      expect(
        clock.remaining(DateTime(2026, 5, 10, 22)),
        const Duration(hours: 6),
      );
      expect(
        clock.remaining(DateTime(2026, 5, 11, 3, 30)),
        const Duration(minutes: 30),
      );
    });

    test('конец дня можно поставить на полночь', () {
      const midnight = GameClock(dayEndMinutes: 0);
      expect(midnight.dayOf(DateTime(2026, 5, 10)), Day(2026, 5, 10));
      expect(midnight.endOf(Day(2026, 5, 10)), DateTime(2026, 5, 11));
    });
  });

  group('ISO-недели', () {
    test('в 2026 году 53 недели, в 2027 — 52', () {
      expect(IsoWeek.weeksInYear(2026), 53);
      expect(IsoWeek.weeksInYear(2027), 52);
    });

    test('1 января 2027 лежит в последней неделе 2026', () {
      final week = IsoWeek.of(Day(2027, 1, 1));
      expect(week.key, '2026-W53');
      expect(week.next.key, '2027-W01');
    });

    test('ключ разбирается обратно', () {
      for (var d = Day(2024, 12, 20); d.year < 2027; d = d.addDays(5)) {
        final week = IsoWeek.of(d);
        expect(IsoWeek.parse(week.key), week);
        expect(week.monday.weekday, 1);
        expect(week.days, contains(d));
      }
    });
  });

  test('месяц: границы, недели, соседи', () {
    const february = YearMonth(2028, 2);
    expect(february.last, Day(2028, 2, 29));
    expect(february.weeks.first.days, contains(february.first));
    expect(february.weeks.last.days, contains(february.last));
    expect(const YearMonth(2026, 12).next, const YearMonth(2027, 1));
    expect(const YearMonth(2026, 1).previous, const YearMonth(2025, 12));
  });

  test('неверные даты отвергаются', () {
    expect(() => Day.parse('2026-02-31'), throwsFormatException);
    expect(() => Day.parse('вчера'), throwsFormatException);
    expect(Day.parse('2026-02-28').next.iso, '2026-03-01');
  });
}
