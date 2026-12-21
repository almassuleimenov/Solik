import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

/// Стартовые категории и нормы. Всё это меняется в настройках.
Future<void> seedDefaultCatalog(AppDatabase db) async {
  await db.batch((batch) {
    batch.insertAll(db.categories, [
      for (final (index, category) in QuestCategory.values.indexed)
        CategoriesCompanion.insert(
          id: category.id,
          sort: index,
          // Учёба закрывается минутами или заданием, остальное — целиком.
          anyItem: Value(category == QuestCategory.intellect),
        ),
    ]);
    batch.insertAll(db.questItems, [
      for (final (index, item) in _items.indexed)
        QuestItemsCompanion.insert(
          id: item.$1,
          categoryId: item.$2.id,
          name: item.$3,
          unit: item.$4,
          target: item.$5,
          enabled: Value(item.$6),
          sort: index,
        ),
    ]);
  });
}

const _items = <(String, QuestCategory, String, String, double, bool)>[
  ('pushups', QuestCategory.strength, 'Отжимания', 'раз', 30, true),
  ('squats', QuestCategory.strength, 'Приседания', 'раз', 30, true),
  ('abs', QuestCategory.strength, 'Пресс', 'раз', 30, true),
  ('pullups', QuestCategory.strength, 'Подтягивания', 'раз', 5, false),
  (ItemIds.runKm, QuestCategory.strength, 'Бег', 'км', 2, false),
  (ItemIds.gymMinutes, QuestCategory.strength, 'Зал', 'мин', 45, false),
  (ItemIds.steps, QuestCategory.strength, 'Шаги', 'шагов', 8000, false),
  (ItemIds.solved, QuestCategory.agility, 'Задачи', 'задач', 2, true),
  (ItemIds.studyMinutes, QuestCategory.intellect, 'Учёба', 'мин', 60, true),
  (ItemIds.studyTasks, QuestCategory.intellect, 'Задания', 'шт', 1, true),
  (ItemIds.korean, QuestCategory.languages, 'Корейский', 'мин', 30, true),
  (ItemIds.english, QuestCategory.languages, 'Английский', 'мин', 30, true),
  (ItemIds.focusMinutes, QuestCategory.wealth, 'Фокус', 'мин', 60, true),
  // 750 минут после полудня = 00:30.
  (ItemIds.bedtime, QuestCategory.vitality, 'Лечь до', bedtimeUnit, 750, true),
];
