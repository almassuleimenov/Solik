import 'package:sistema/core/time/day.dart';

/// Правила игрового времени: день заканчивается не в полночь, а в
/// [dayEndMinutes] минут следующего календарного дня (по умолчанию 04:00).
class GameClock {
  const GameClock({this.dayEndMinutes = 4 * 60});

  final int dayEndMinutes;

  /// Игровой день, которому принадлежит момент [now] (местное время).
  Day dayOf(DateTime now) {
    final calendar = Day.fromDateTime(now);
    // Сравниваем показания часов, а не длительности: в ночь перевода
    // часов вычитание четырёх часов дало бы неверную дату.
    final minutes = now.hour * 60 + now.minute;
    return minutes < dayEndMinutes ? calendar.previous : calendar;
  }

  /// Момент, в который день [day] заканчивается.
  DateTime endOf(Day day) =>
      dayEndMinutes == 0 ? day.next.at(0) : day.next.at(dayEndMinutes);

  Duration remaining(DateTime now) => endOf(dayOf(now)).difference(now);
}
