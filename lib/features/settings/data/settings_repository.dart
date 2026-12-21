import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/data/day_repository.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/settings/domain/app_settings.dart';

/// Настройки, категории, нормы и справочники.
class SettingsRepository {
  SettingsRepository(this._db, this._days);

  static const _key = 'app';

  final AppDatabase _db;
  final DayRepository _days;

  Future<AppSettings> read() async {
    final row = await (_db.select(
      _db.settings,
    )..where((t) => t.key.equals(_key))).getSingleOrNull();
    if (row == null) return const AppSettings();
    return AppSettings.fromJson(jsonDecode(row.value) as Map<String, dynamic>);
  }

  /// Читает, меняет и пишет в одной транзакции: параллельные обновления
  /// (синхронизация и экран настроек) не затирают друг друга.
  Future<AppSettings> update(AppSettings Function(AppSettings) change) =>
      _db.transaction(() async {
        final next = change(await read());
        await _db
            .into(_db.settings)
            .insertOnConflictUpdate(
              SettingsCompanion.insert(
                key: _key,
                value: jsonEncode(next.toJson()),
              ),
            );
        return next;
      });

  Future<void> updateCategory(
    QuestCategory category,
    CategoriesCompanion change,
    Day today,
  ) => _db.transaction(() async {
    await (_db.update(
      _db.categories,
    )..where((t) => t.id.equals(category.id))).write(change);
    await _days.refreshNorms(today);
  });

  Future<void> updateItem(String id, QuestItemsCompanion change, Day today) =>
      _db.transaction(() async {
        await (_db.update(
          _db.questItems,
        )..where((t) => t.id.equals(id))).write(change);
        await _days.refreshNorms(today);
      });

  Future<void> addItem({
    required QuestCategory category,
    required String name,
    required String unit,
    required double target,
    required DateTime now,
    required Day today,
  }) => _db.transaction(() async {
    final last = await _db.questItems.count().getSingle();
    await _db
        .into(_db.questItems)
        .insert(
          QuestItemsCompanion.insert(
            id: 'custom_${now.microsecondsSinceEpoch}',
            categoryId: category.id,
            name: name,
            unit: unit,
            target: target,
            sort: last,
          ),
        );
    await _days.refreshNorms(today);
  });

  Future<void> addSubject(String name) =>
      _db.into(_db.subjects).insert(SubjectsCompanion.insert(name: name));

  Future<void> archiveSubject(int id) =>
      (_db.update(_db.subjects)..where((t) => t.id.equals(id))).write(
        const SubjectsCompanion(archived: Value(true)),
      );

  Future<void> addProject(String name) =>
      _db.into(_db.projects).insert(ProjectsCompanion.insert(name: name));

  Future<void> archiveProject(int id) =>
      (_db.update(_db.projects)..where((t) => t.id.equals(id))).write(
        const ProjectsCompanion(archived: Value(true)),
      );

  /// Стирает прогресс, но оставляет настройки, нормы и справочники.
  /// Вызывающий обязан сначала сделать резервную копию.
  Future<void> resetProgress() => _db.transaction(() async {
    for (final table in [
      _db.entries,
      _db.incomes,
      _db.sleepLogs,
      _db.bosses,
      _db.titles,
      _db.reflections,
      _db.dayNorms,
      _db.days,
    ]) {
      await _db.delete(table as TableInfo<Table, dynamic>).go();
    }
    await update(
      (s) => s.copyWith(celebratedLevel: 1, pendingBedAt: () => null),
    );
  });
}
