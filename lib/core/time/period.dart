import 'package:sistema/core/time/day.dart';

/// ISO-неделя: понедельник–воскресенье, в году 52 или 53 недели.
class IsoWeek implements Comparable<IsoWeek> {
  IsoWeek._(this.year, this.number, this.monday);

  factory IsoWeek.of(Day day) {
    // Год недели определяет её четверг.
    final thursday = day.addDays(4 - day.weekday);
    final firstJan = Day(thursday.year, 1, 1);
    final number = thursday.differenceInDays(firstJan) ~/ 7 + 1;
    return IsoWeek._(thursday.year, number, day.addDays(1 - day.weekday));
  }

  factory IsoWeek.parse(String key) {
    final match = RegExp(r'^(\d{4})-W(\d{2})$').firstMatch(key);
    if (match == null) throw FormatException('Неверная неделя', key);
    final year = int.parse(match[1]!);
    // 4 января всегда лежит в первой ISO-неделе.
    final first = IsoWeek.of(Day(year, 1, 4));
    return IsoWeek.of(first.monday.addDays(7 * (int.parse(match[2]!) - 1)));
  }

  final int year;
  final int number;
  final Day monday;

  Day get sunday => monday.addDays(6);
  List<Day> get days => monday.to(sunday).toList();
  IsoWeek get next => IsoWeek.of(monday.addDays(7));
  IsoWeek get previous => IsoWeek.of(monday.addDays(-7));
  String get key => '$year-W${number.toString().padLeft(2, '0')}';

  static int weeksInYear(int year) => IsoWeek.of(Day(year, 12, 28)).number;

  @override
  int compareTo(IsoWeek other) => monday.compareTo(other.monday);

  @override
  bool operator ==(Object other) => other is IsoWeek && other.monday == monday;

  @override
  int get hashCode => monday.hashCode;
}

/// Календарный месяц.
class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month);

  factory YearMonth.of(Day day) => YearMonth(day.year, day.month);

  factory YearMonth.parse(String key) {
    final match = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(key);
    if (match == null) throw FormatException('Неверный месяц', key);
    return YearMonth(int.parse(match[1]!), int.parse(match[2]!));
  }

  final int year;
  final int month;

  Day get first => Day(year, month, 1);
  Day get last => next.first.previous;
  List<Day> get days => first.to(last).toList();
  YearMonth get next =>
      month == 12 ? YearMonth(year + 1, 1) : YearMonth(year, month + 1);
  YearMonth get previous =>
      month == 1 ? YearMonth(year - 1, 12) : YearMonth(year, month - 1);
  String get key => '$year-${month.toString().padLeft(2, '0')}';

  /// Недели, которые пересекают месяц (крайние могут выходить за него).
  List<IsoWeek> get weeks {
    final result = <IsoWeek>[];
    for (var w = IsoWeek.of(first); !w.monday.isAfter(last); w = w.next) {
      result.add(w);
    }
    return result;
  }

  @override
  int compareTo(YearMonth other) => first.compareTo(other.first);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}
