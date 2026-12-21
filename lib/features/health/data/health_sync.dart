import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'package:sistema/core/config/build_flags.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/health/domain/health_mapping.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

enum HealthStatus { off, unavailable, synced }

/// Подтягивает тренировки, шаги и сон из Apple Health.
///
/// Любая ошибка HealthKit (нет capability у подписи, нет доступа) превращается
/// в [HealthStatus.unavailable]: приложение остаётся полностью ручным.
class HealthSync {
  HealthSync(this._db, this._settings, this._now);

  static const _types = [
    HealthDataType.WORKOUT,
    HealthDataType.STEPS,
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
  ];
  static const _daysBack = 7;

  final AppDatabase _db;
  final SettingsRepository _settings;
  final DateTime Function() _now;
  final _health = Health();

  Future<bool> requestAccess() async {
    if (!BuildFlags.health) return false;
    try {
      await _health.configure();
      return await _health.requestAuthorization(_types);
    } on HealthException {
      return false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<HealthStatus> sync(Day firstDay) async {
    final settings = await _settings.read();
    if (!BuildFlags.health || !settings.healthEnabled) return HealthStatus.off;
    final clock = GameClock(dayEndMinutes: settings.dayEndMinutes);
    final now = _now();
    final today = clock.dayOf(now);
    final windowStart = today.addDays(-_daysBack);
    final first = windowStart.isBefore(firstDay) ? firstDay : windowStart;
    try {
      await _health.configure();
      final points = await _health.getHealthDataFromTypes(
        types: _types.where((t) => t != HealthDataType.STEPS).toList(),
        // Ночь перед первым днём началась накануне.
        startTime: first.previous.at(12 * 60),
        endTime: now,
      );
      final samples = points.map(_toSample).nonNulls.toList();
      final steps = <Day, int>{
        for (final day in first.to(today))
          day: await _health.getTotalStepsInInterval(
            day.at(settings.dayEndMinutes),
            day == today ? now : clock.endOf(day),
          ),
      };
      await _store(samples, steps, clock, first);
      return HealthStatus.synced;
    } on HealthException {
      return HealthStatus.unavailable;
    } on PlatformException {
      return HealthStatus.unavailable;
    } on MissingPluginException {
      return HealthStatus.unavailable;
    }
  }

  Future<void> _store(
    List<HealthSample> samples,
    Map<Day, int> steps,
    GameClock clock,
    Day first,
  ) => _db.transaction(() async {
    for (final entry in mapWorkouts(samples, clock)) {
      if (entry.day.isBefore(first)) continue;
      await _db
          .into(_db.entries)
          .insert(_companion(entry), mode: InsertMode.insertOrIgnore);
    }
    for (final MapEntry(key: day, value: count) in steps.entries) {
      if (count <= 0) continue;
      final id = 'health:steps:${day.iso}';
      final known = await (_db.select(
        _db.entries,
      )..where((t) => t.externalId.equals(id))).getSingleOrNull();
      // Шаги растут весь день: обновляем строку, а не добавляем новую.
      if (known == null) {
        await _db
            .into(_db.entries)
            .insert(
              _companion(
                HealthEntry(
                  externalId: id,
                  day: day,
                  itemId: ItemIds.steps,
                  amount: count.toDouble(),
                  at: _now(),
                ),
              ),
            );
      } else if (known.amount != count) {
        await (_db.update(_db.entries)..where((t) => t.id.equals(known.id)))
            .write(EntriesCompanion(amount: Value(count.toDouble())));
      }
    }
    for (final MapEntry(key: day, value: night) in mapSleep(samples).entries) {
      if (day.isBefore(first)) continue;
      final known = await (_db.select(
        _db.sleepLogs,
      )..where((t) => t.date.equals(day.iso))).getSingleOrNull();
      // Введённое руками важнее автоматического.
      if (known != null && known.source != 'health') continue;
      await _db
          .into(_db.sleepLogs)
          .insertOnConflictUpdate(
            SleepLogsCompanion.insert(
              date: day.iso,
              bedAt: night.$1,
              wakeAt: night.$2,
              source: const Value('health'),
            ),
          );
    }
  });

  EntriesCompanion _companion(HealthEntry entry) => EntriesCompanion.insert(
    date: entry.day.iso,
    itemId: entry.itemId,
    categoryId: QuestCategory.strength.id,
    amount: entry.amount,
    source: const Value('health'),
    externalId: Value(entry.externalId),
    createdAt: entry.at,
  );

  static HealthSample? _toSample(HealthDataPoint point) {
    final value = point.value;
    if (value is WorkoutHealthValue) {
      final isRun =
          value.workoutActivityType == HealthWorkoutActivityType.RUNNING ||
          value.workoutActivityType ==
              HealthWorkoutActivityType.RUNNING_TREADMILL;
      return HealthSample(
        id: point.uuid,
        kind: isRun ? HealthSampleKind.run : HealthSampleKind.workout,
        start: point.dateFrom,
        end: point.dateTo,
        meters: (value.totalDistance ?? 0).toDouble(),
      );
    }
    return HealthSample(
      id: point.uuid,
      kind: HealthSampleKind.sleep,
      start: point.dateFrom,
      end: point.dateTo,
    );
  }
}
