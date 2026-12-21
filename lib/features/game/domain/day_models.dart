import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/level_curve.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

/// Норма одного пункта в том виде, в каком она действовала в конкретный день.
class ItemNorm {
  const ItemNorm({
    required this.itemId,
    required this.category,
    required this.name,
    required this.unit,
    required this.target,
    this.xpWeight = 1,
    this.anyItem = false,
    this.sort = 0,
  });

  final String itemId;
  final QuestCategory category;
  final String name;
  final String unit;
  final double target;
  final double xpWeight;
  final bool anyItem;
  final int sort;

  bool get isBedtime => unit == bedtimeUnit;
}

/// Исходные данные одного дня.
class DayInput {
  const DayInput({
    required this.day,
    required this.norms,
    this.amounts = const {},
    this.isRest = false,
  });

  final Day day;
  final List<ItemNorm> norms;

  /// Сделано за день по пунктам. Для сна — время отбоя в минутах от полудня.
  final Map<String, double> amounts;
  final bool isRest;
}

class ItemResult {
  const ItemResult({required this.norm, required this.amount});

  final ItemNorm norm;

  /// null: записей нет.
  final double? amount;

  /// 1 = норма выполнена, больше 1 = сделано сверх нормы.
  double get ratio {
    final value = amount;
    if (value == null) return 0;
    if (norm.isBedtime) return value <= norm.target ? 1 : 0;
    if (norm.target <= 0) return 1;
    return value / norm.target;
  }

  // Допуск нужен для сумм вроде 0.1 + 0.2 км.
  bool get isDone => ratio >= 1 - 1e-9;
}

class CategoryResult {
  const CategoryResult({
    required this.category,
    required this.items,
    required this.baseXp,
    required this.bonusXp,
  });

  final QuestCategory category;
  final List<ItemResult> items;
  final int baseXp;
  final int bonusXp;

  bool get anyItem => items.first.norm.anyItem;
  int get xp => baseXp + bonusXp;

  bool get isDone => anyItem
      ? items.any((item) => item.isDone)
      : items.every((item) => item.isDone);

  /// Доля выполнения от 0 до 1.
  double get completion {
    final ratios = items.map((item) => item.ratio.clamp(0.0, 1.0));
    if (anyItem) return ratios.reduce((a, b) => a > b ? a : b);
    return ratios.reduce((a, b) => a + b) / items.length;
  }
}

/// Штрафной квест: сделать за день норму пункта и ещё половину сверху.
class PenaltyQuest {
  const PenaltyQuest({
    required this.norm,
    required this.required,
    required this.amount,
    required this.failedDay,
  });

  final ItemNorm norm;
  final double required;
  final double amount;

  /// День, за который назначен штраф.
  final Day failedDay;

  bool get isDone => amount >= required - 1e-9;
}

class DayResult {
  const DayResult({
    required this.day,
    required this.isRest,
    required this.isOpen,
    required this.categories,
    required this.questXp,
    required this.fullDayXp,
    required this.penaltyXp,
    required this.bossXp,
    required this.penalty,
    required this.streak,
    required this.misses,
  });

  final Day day;
  final bool isRest;

  /// День ещё идёт: провалить его пока нельзя.
  final bool isOpen;
  final List<CategoryResult> categories;
  final int questXp;
  final int fullDayXp;

  /// Списанный штраф, положительное число.
  final int penaltyXp;
  final int bossXp;
  final PenaltyQuest? penalty;

  /// Стрик после этого дня.
  final int streak;

  /// Пропущено дней подряд, считая этот.
  final int misses;

  int get xp => questXp + fullDayXp + bossXp - penaltyXp;
  bool get isComplete =>
      categories.isNotEmpty && categories.every((c) => c.isDone);
  bool get isFailed =>
      !isOpen && !isRest && categories.isNotEmpty && !isComplete;
  int get doneCount => categories.where((c) => c.isDone).length;

  double get completion => categories.isEmpty
      ? 0
      : categories.map((c) => c.completion).reduce((a, b) => a + b) /
            categories.length;
}

/// Полное состояние игры, вычисленное из истории.
class GameSnapshot {
  const GameSnapshot({
    required this.days,
    required this.totalXp,
    required this.progress,
    required this.categoryXp,
    required this.streak,
    required this.bestStreak,
    required this.completedDays,
  });

  final Map<Day, DayResult> days;
  final int totalXp;
  final LevelProgress progress;
  final Map<QuestCategory, int> categoryXp;
  final int streak;
  final int bestStreak;
  final int completedDays;

  int get level => progress.level;
  Rank get rank => progress.rank;

  /// Стат растёт на единицу за каждые 100 XP своей категории.
  int stat(QuestCategory category) => 10 + (categoryXp[category] ?? 0) ~/ 100;
}
