import 'package:intl/intl.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

const _locale = 'ru';

/// 1 → «день», 3 → «дня», 5 → «дней».
String plural(num value, String one, String few, String many) {
  final n = value.abs().truncate() % 100;
  if (n >= 11 && n <= 14) return many;
  return switch (n % 10) {
    1 => one,
    2 || 3 || 4 => few,
    _ => many,
  };
}

String countDays(int value) => '$value ${plural(value, 'день', 'дня', 'дней')}';

/// Число без лишних нулей: 3, 2,5, 12 000.
String formatNumber(num value) => NumberFormat.decimalPatternDigits(
  locale: _locale,
  decimalDigits: value == value.roundToDouble() ? 0 : 1,
).format(value);

String formatAmount(num value, String unit) => unit == bedtimeUnit
    ? formatMinutes(minuteOfDayFromNoon(value.round()))
    : '${formatNumber(value)} $unit'.trim();

/// Минуты от полуночи в виде `08:05`.
String formatMinutes(int minuteOfDay) =>
    '${(minuteOfDay ~/ 60).toString().padLeft(2, '0')}:'
    '${(minuteOfDay % 60).toString().padLeft(2, '0')}';

String formatTime(DateTime time) => formatMinutes(time.hour * 60 + time.minute);

String formatDuration(Duration value) {
  final hours = value.inHours;
  final minutes = value.inMinutes % 60;
  if (hours == 0) return '$minutes мин';
  return minutes == 0 ? '$hours ч' : '$hours ч $minutes мин';
}

String formatHours(Duration value) {
  final hours = (value.inMinutes / 60).round();
  return '$hours ${plural(hours, 'час', 'часа', 'часов')}';
}

String formatMoney(double value, String currency) {
  final symbol = switch (currency) {
    'USD' => r'$',
    'KRW' => '₩',
    _ => '₸',
  };
  return '${NumberFormat.decimalPatternDigits(locale: _locale, decimalDigits: 0).format(value)} $symbol';
}

DateTime _date(Day day) => DateTime(day.year, day.month, day.day);

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// «Понедельник, 21 декабря».
String formatDayLong(Day day) =>
    _capitalize(DateFormat('EEEE, d MMMM', _locale).format(_date(day)));

/// «21 дек.».
String formatDayShort(Day day) =>
    DateFormat('d MMM', _locale).format(_date(day));

/// «Декабрь 2026».
String formatMonth(YearMonth month) =>
    _capitalize(DateFormat('LLLL y', _locale).format(_date(month.first)));

String formatMonthName(int month) =>
    _capitalize(DateFormat('LLLL', _locale).format(DateTime(2026, month)));

const weekdayShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

/// «21–27 декабря» или «28 дек. – 3 янв.».
String formatWeekRange(IsoWeek week) {
  final (from, to) = (week.monday, week.sunday);
  if (from.month == to.month) {
    return '${from.day}–${DateFormat('d MMMM', _locale).format(_date(to))}';
  }
  return '${formatDayShort(from)} – ${formatDayShort(to)}';
}

/// Число из поля ввода: понимает запятую и пробелы-разделители.
double? parseNumber(String text) {
  final value = double.tryParse(
    text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.'),
  );
  return value != null && value.isFinite ? value : null;
}
