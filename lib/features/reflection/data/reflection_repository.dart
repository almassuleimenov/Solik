import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';

/// Рефлексии недель (`2026-W52`) и месяцев (`2026-12`).
class ReflectionRepository {
  ReflectionRepository(this._db, this._now);

  final AppDatabase _db;
  final DateTime Function() _now;

  Future<void> save({
    required String period,
    required String wentWell,
    required String wentWrong,
    required String change,
  }) => _db
      .into(_db.reflections)
      .insertOnConflictUpdate(
        ReflectionsCompanion.insert(
          period: period,
          wentWell: Value(wentWell.trim()),
          wentWrong: Value(wentWrong.trim()),
          change: Value(change.trim()),
          updatedAt: _now(),
        ),
      );
}
