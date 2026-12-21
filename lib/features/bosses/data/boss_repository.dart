import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';

class BossRepository {
  BossRepository(this._db);

  final AppDatabase _db;

  Future<void> create({
    required String title,
    required BossMetric metric,
    required String unit,
    required double startValue,
    required double targetValue,
    required BossPeriod period,
    required Day startDate,
    required Day deadline,
    required int rewardXp,
    String rewardTitle = '',
  }) => _db
      .into(_db.bosses)
      .insert(
        BossesCompanion.insert(
          title: title,
          metric: metric.id,
          unit: Value(unit),
          startValue: Value(startValue),
          manualValue: Value(startValue),
          targetValue: targetValue,
          period: period.id,
          startDate: startDate.iso,
          deadline: deadline.iso,
          rewardXp: rewardXp,
          rewardTitle: Value(rewardTitle),
        ),
      );

  Future<void> setManualValue(int id, double value) =>
      (_db.update(_db.bosses)..where((t) => t.id.equals(id))).write(
        BossesCompanion(manualValue: Value(value)),
      );

  Future<void> delete(int id) =>
      (_db.delete(_db.bosses)..where((t) => t.id.equals(id))).go();
}
