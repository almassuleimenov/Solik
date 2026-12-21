import 'package:sistema/core/format.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';

class PlannedNotification {
  const PlannedNotification(this.at, this.title, this.body);

  final DateTime at;
  final String title;
  final String body;

  @override
  bool operator ==(Object other) =>
      other is PlannedNotification &&
      other.at == at &&
      other.title == title &&
      other.body == body;

  @override
  int get hashCode => Object.hash(at, title, body);

  @override
  String toString() => '$at $title | $body';
}

/// Составляет расписание на [horizon] дней вперёд.
///
/// iOS держит не больше 64 отложенных уведомлений и показывает их сама, даже
/// если приложение не запускали. Поэтому расписание исходит из того, что
/// приложение больше не откроют: будущие дни считаются незакрытыми. Как
/// только квест закрыт, расписание составляется заново.
List<PlannedNotification> planNotifications(
  World world,
  DateTime now, {
  int horizon = 12,
}) {
  final settings = world.settings;
  if (!settings.notificationsEnabled) return const [];

  final today = world.todayResult;
  final questNames = [for (final c in today.categories) c.category.label]
      .join(', ');
  final plan = <PlannedNotification>[];
  void add(DateTime at, String title, String body) {
    if (at.isAfter(now)) {
      plan.add(PlannedNotification(at, '[Система] $title', body));
    }
  }

  // Перед сегодняшним днём штраф известен точно, дальше — предположение.
  var previousFailed = today.penalty != null;
  for (var offset = 0; offset < horizon; offset++) {
    final day = world.today.addDays(offset);
    final isToday = offset == 0;
    final isRest = world.days[day]?.isRest ?? false;
    final isClosed = isToday && today.isComplete;

    if (!isRest && questNames.isNotEmpty) {
      add(
        day.at(settings.morningMinutes),
        previousFailed
            ? 'Назначен штрафной квест'
            : 'Ежедневные квесты получены',
        previousFailed && isToday
            ? '${_penaltyText(today.penalty!)}. Сегодня: $questNames'
            : 'Сегодня: $questNames',
      );
    }

    if (!isRest && !isClosed && questNames.isNotEmpty) {
      final left = isToday
          ? today.categories
                .where((c) => !c.isDone)
                .map((c) => c.category.label)
                .join(', ')
          : questNames;
      final end = world.clock.endOf(day);
      // Время вечера, которое позже полуночи, относится к концу этого дня.
      final evening = settings.eveningMinutes < settings.dayEndMinutes
          ? day.next.at(settings.eveningMinutes)
          : day.at(settings.eveningMinutes);
      add(
        evening,
        'Ежедневный квест не выполнен',
        'Осталось ${formatHours(end.difference(evening))}. '
            'Невыполнено: $left',
      );
      add(
        end.subtract(const Duration(hours: 1)),
        'Последнее предупреждение',
        'Через час день закроется, и завтра ждёт штраф. Невыполнено: $left',
      );
    }

    if (_bedtime(today) case final bedtime?) {
      final date = bedtime < 12 * 60 ? day.next : day;
      add(
        date.at(bedtime).subtract(const Duration(minutes: 30)),
        'Пора спать',
        'Отбой в ${formatMinutes(bedtime)}. Осталось 30 минут',
      );
    }

    if (day.weekday == DateTime.sunday &&
        !world.reflections.containsKey(IsoWeek.of(day).key)) {
      add(
        day.at(settings.weeklyMinutes),
        'Неделя подходит к концу',
        'Подведи итоги: что получилось, что нет и что изменить',
      );
    }

    if (!isRest) previousFailed = !isClosed;
  }
  return plan..sort((a, b) => a.at.compareTo(b.at));
}

String _penaltyText(PenaltyQuest penalty) =>
    '${penalty.norm.name}: ${formatAmount(penalty.required, penalty.norm.unit)}';

int? _bedtime(DayResult today) {
  for (final category in today.categories) {
    if (category.category != QuestCategory.vitality) continue;
    for (final item in category.items) {
      if (item.norm.isBedtime) {
        return minuteOfDayFromNoon(item.norm.target.round());
      }
    }
  }
  return null;
}
