import 'package:collection/collection.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';

/// Итоги любого набора дней: недели, месяца или года. Считаются из дневных
/// данных при каждом показе, отдельно нигде не хранятся.
class PeriodStats {
  const PeriodStats({
    required this.days,
    required this.xp,
    required this.completed,
    required this.failed,
    required this.rest,
    required this.completion,
    required this.totals,
    required this.incomeKzt,
    required this.averageSleep,
  });

  factory PeriodStats.of(World world, Iterable<Day> period) {
    final range = period.toList();
    final results = [for (final day in range) ?world.game.days[day]];
    final active = results.where((r) => !r.isRest && r.categories.isNotEmpty);

    final byCategory = groupBy(
      active.expand((r) => r.categories),
      (CategoryResult c) => c.category,
    );
    final totals = <String, double>{};
    for (final day in range) {
      for (final entry in world.entriesByDay[day] ?? const []) {
        totals.update(
          entry.itemId,
          (sum) => sum + entry.amount,
          ifAbsent: () => entry.amount,
        );
      }
    }
    final sleep = [
      for (final day in range)
        if (world.sleeps[day] case final s?)
          s.wakeAt.difference(s.bedAt).inMinutes,
    ];
    return PeriodStats(
      days: results,
      xp: results.map((r) => r.xp).sum,
      completed: active.where((r) => r.isComplete).length,
      failed: results.where((r) => r.isFailed).length,
      rest: results.where((r) => r.isRest).length,
      completion: byCategory.map(
        (category, list) =>
            MapEntry(category, list.map((c) => c.completion).average),
      ),
      totals: totals,
      incomeKzt: range
          .expand((d) => world.incomesByDay[d] ?? const [])
          .map((income) => incomeInKzt(income))
          .sum,
      averageSleep: sleep.isEmpty
          ? null
          : Duration(minutes: sleep.average.round()),
    );
  }

  /// Прожитые дни периода по порядку.
  final List<DayResult> days;
  final int xp;
  final int completed;
  final int failed;
  final int rest;

  /// Средняя доля выполнения категории за активные дни, от 0 до 1.
  final Map<QuestCategory, double> completion;

  /// Суммы по пунктам: минуты, задачи, километры.
  final Map<String, double> totals;
  final double incomeKzt;
  final Duration? averageSleep;

  double total(String itemId) => totals[itemId] ?? 0;

  double get languageMinutes => total(ItemIds.korean) + total(ItemIds.english);
}
