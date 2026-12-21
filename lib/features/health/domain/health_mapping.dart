import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

enum HealthSampleKind { run, workout, sleep }

/// Запись Apple Health, сведённая к тому, что нужно игре.
class HealthSample {
  const HealthSample({
    required this.id,
    required this.kind,
    required this.start,
    required this.end,
    this.meters = 0,
  });

  final String id;
  final HealthSampleKind kind;
  final DateTime start;
  final DateTime end;
  final double meters;
}

class HealthEntry {
  const HealthEntry({
    required this.externalId,
    required this.day,
    required this.itemId,
    required this.amount,
    required this.at,
  });

  final String externalId;
  final Day day;
  final String itemId;
  final double amount;
  final DateTime at;
}

/// Бег считается в километрах, остальные тренировки — в минутах зала.
List<HealthEntry> mapWorkouts(Iterable<HealthSample> samples, GameClock clock) {
  return [
    for (final sample in samples)
      if (sample.kind == HealthSampleKind.run && sample.meters > 0)
        HealthEntry(
          externalId: 'health:${sample.id}',
          day: clock.dayOf(sample.end),
          itemId: ItemIds.runKm,
          amount: (sample.meters / 10).round() / 100,
          at: sample.end,
        )
      else if (sample.kind == HealthSampleKind.workout)
        HealthEntry(
          externalId: 'health:${sample.id}',
          day: clock.dayOf(sample.end),
          itemId: ItemIds.gymMinutes,
          amount: sample.end.difference(sample.start).inMinutes.toDouble(),
          at: sample.end,
        ),
  ].where((entry) => entry.amount > 0).toList();
}

/// Склеивает фазы сна в ночи и берёт самую длинную для каждого дня
/// пробуждения: дневной сон не должен подменить ночной.
Map<Day, (DateTime bedAt, DateTime wakeAt)> mapSleep(
  Iterable<HealthSample> samples, {
  Duration maxGap = const Duration(hours: 1),
}) {
  final phases = samples.where((s) => s.kind == HealthSampleKind.sleep).toList()
    ..sort((a, b) => a.start.compareTo(b.start));
  final nights = <(DateTime, DateTime)>[];
  for (final phase in phases) {
    if (nights.isNotEmpty && !phase.start.isAfter(nights.last.$2.add(maxGap))) {
      final (start, end) = nights.last;
      nights.last = (start, phase.end.isAfter(end) ? phase.end : end);
    } else {
      nights.add((phase.start, phase.end));
    }
  }
  final result = <Day, (DateTime, DateTime)>{};
  for (final night in nights) {
    final day = Day.fromDateTime(night.$2);
    final known = result[day];
    if (known == null ||
        night.$2.difference(night.$1) > known.$2.difference(known.$1)) {
      result[day] = night;
    }
  }
  return result;
}
