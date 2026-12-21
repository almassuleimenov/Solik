/// Календарная дата без времени и часового пояса.
///
/// Все данные приложения привязаны к [Day], а не к [DateTime]: так смена
/// часового пояса или перевод часов не сдвигают историю.
class Day implements Comparable<Day> {
  Day(int year, int month, int day) : _utc = DateTime.utc(year, month, day);

  Day._(this._utc);

  /// Дата в формате `yyyy-MM-dd`. Бросает [FormatException] на неверной строке.
  factory Day.parse(String iso) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
    if (match == null) throw FormatException('Неверная дата', iso);
    final day = Day(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
    // DateTime молча превращает 31 февраля в 3 марта: ловим это.
    if (day.iso != iso) throw FormatException('Несуществующая дата', iso);
    return day;
  }

  factory Day.fromDateTime(DateTime value) =>
      Day(value.year, value.month, value.day);

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// 1 = понедельник, 7 = воскресенье.
  int get weekday => _utc.weekday;

  String get iso =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  Day addDays(int days) => Day._(_utc.add(Duration(days: days)));
  Day get next => addDays(1);
  Day get previous => addDays(-1);

  int differenceInDays(Day other) => _utc.difference(other._utc).inDays;

  bool isBefore(Day other) => _utc.isBefore(other._utc);
  bool isAfter(Day other) => _utc.isAfter(other._utc);

  /// Местное время этой даты; [minutes] отсчитываются от полуночи.
  DateTime at(int minutes) =>
      DateTime(year, month, day, minutes ~/ 60, minutes % 60);

  /// Все даты от этой до [last] включительно.
  Iterable<Day> to(Day last) sync* {
    for (var d = this; !d.isAfter(last); d = d.next) {
      yield d;
    }
  }

  @override
  int compareTo(Day other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is Day && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  @override
  String toString() => iso;
}
