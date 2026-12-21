import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';

/// Заводит дни и снимки норм.
class DayRepository {
  DayRepository(this._db);

  final AppDatabase _db;

  /// Создаёт все недостающие дни от первого до [today]. Если приложение не
  /// открывали неделю, пропущенные дни появятся с теми нормами, что тогда и
  /// действовали: без запуска приложения нормы измениться не могли.
  Future<void> ensureDays(Day today) => _db.transaction(() async {
    final dates = await (_db.select(
      _db.days,
    )..orderBy([(t) => OrderingTerm(expression: t.date)])).get();
    final known = {for (final row in dates) row.date};
    final first = dates.isEmpty ? today : Day.parse(dates.first.date);

    final withNorms = _db.selectOnly(_db.dayNorms, distinct: true)
      ..addColumns([_db.dayNorms.date]);
    final snapshotted = {
      for (final row in await withNorms.get()) row.read(_db.dayNorms.date),
    };

    // Обычный случай: сегодня уже заведено, писать нечего.
    for (final day in first.to(today)) {
      if (!known.contains(day.iso)) {
        await _db.into(_db.days).insert(DaysCompanion.insert(date: day.iso));
      }
      // Строка дня без снимка бывает у заранее отмеченного отдыха.
      if (!snapshotted.contains(day.iso)) await refreshNorms(day);
    }
  });

  /// Записывает в день [day] нормы, действующие сейчас. Вызывать только для
  /// текущего дня: снимки прошлых дней неприкосновенны.
  Future<void> refreshNorms(Day day) => _db.transaction(() async {
    final query =
        _db.select(_db.questItems).join([
          innerJoin(
            _db.categories,
            _db.categories.id.equalsExp(_db.questItems.categoryId),
          ),
        ])..where(
          _db.categories.enabled &
              _db.questItems.enabled &
              _db.questItems.archived.not(),
        );
    final rows = await query.get();
    await (_db.delete(_db.dayNorms)..where((t) => t.date.equals(day.iso))).go();
    // Без этой проверки день без норм будил бы поток обновлений бесконечно.
    if (rows.isEmpty) return;
    await _db.batch(
      (batch) => batch.insertAll(_db.dayNorms, [
        for (final row in rows)
          _norm(
            day,
            row.readTable(_db.questItems),
            row.readTable(_db.categories),
          ),
      ]),
    );
  });

  DayNormsCompanion _norm(Day day, QuestItemRow item, CategoryRow category) =>
      DayNormsCompanion.insert(
        date: day.iso,
        itemId: item.id,
        categoryId: category.id,
        name: item.name,
        unit: item.unit,
        target: item.target,
        xpWeight: category.xpWeight,
        anyItem: category.anyItem,
        sort: item.sort,
      );
}
