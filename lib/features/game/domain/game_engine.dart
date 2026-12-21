import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/level_curve.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/xp_rules.dart';

/// Правила игры как чистая функция: история дней на входе, состояние на выходе.
///
/// XP, стрик и штрафы нигде не хранятся. Поэтому правка прошлого дня,
/// импорт копии или поздняя синхронизация не могут рассинхронизировать их
/// с данными: всё просто считается заново.
class GameEngine {
  const GameEngine({
    this.rules = const XpRules(),
    this.curve = const LevelCurve(),
  });

  final XpRules rules;
  final LevelCurve curve;

  /// [inputs] — дни подряд, от первого до [today] включительно.
  GameSnapshot replay(
    Iterable<DayInput> inputs, {
    required Day today,
    Map<Day, int> bossRewards = const {},
  }) {
    final results = <Day, DayResult>{};
    final categoryXp = {for (final c in QuestCategory.values) c: 0};
    var totalXp = 0;
    var streak = 0;
    var bestStreak = 0;
    var misses = 0;
    var completedDays = 0;
    _PendingPenalty? pending;

    final ordered = inputs
        .where((input) => !input.day.isAfter(today))
        .sortedBy((input) => input.day);

    for (final input in ordered) {
      final isOpen = input.day == today;
      final categories = _evaluate(input);
      final complete =
          categories.isNotEmpty && categories.every((c) => c.isDone);
      final bossXp = bossRewards[input.day] ?? 0;

      if (input.isRest || categories.isEmpty) {
        // Отдых замораживает стрик; долг по штрафу переходит на завтра.
        totalXp += bossXp;
        results[input.day] = DayResult(
          day: input.day,
          isRest: input.isRest,
          isOpen: isOpen,
          categories: categories,
          questXp: 0,
          fullDayXp: 0,
          penaltyXp: 0,
          bossXp: bossXp,
          penalty: null,
          streak: streak,
          misses: misses,
        );
        continue;
      }

      final penalty = pending?.forDay(input);
      final questXp = categories.map((c) => c.xp).sum;
      final fullDayXp = complete ? rules.fullDayBonus : 0;
      for (final c in categories) {
        categoryXp[c.category] = categoryXp[c.category]! + c.xp;
      }
      totalXp += questXp + fullDayXp + bossXp;

      if (complete) {
        streak++;
        completedDays++;
        misses = 0;
        bestStreak = math.max(bestStreak, streak);
      } else if (!isOpen) {
        streak = 0;
        misses++;
      }

      var penaltyXp = 0;
      if (!isOpen && penalty != null && !penalty.isDone) {
        // Штраф съедает опыт внутри уровня, но сам уровень не отнимает.
        penaltyXp = math.min(
          rules.penalty(misses),
          curve.progressFor(totalXp).xpInto,
        );
        totalXp -= penaltyXp;
      }

      results[input.day] = DayResult(
        day: input.day,
        isRest: false,
        isOpen: isOpen,
        categories: categories,
        questXp: questXp,
        fullDayXp: fullDayXp,
        penaltyXp: penaltyXp,
        bossXp: bossXp,
        penalty: penalty,
        streak: streak,
        misses: misses,
      );

      if (!isOpen) {
        pending = complete ? null : _assignPenalty(input.day, categories);
      }
    }

    return GameSnapshot(
      days: results,
      totalXp: totalXp,
      progress: curve.progressFor(totalXp),
      categoryXp: categoryXp,
      streak: streak,
      bestStreak: bestStreak,
      completedDays: completedDays,
    );
  }

  List<CategoryResult> _evaluate(DayInput input) {
    final byCategory = groupBy(input.norms, (ItemNorm n) => n.category);
    return [
      for (final category in QuestCategory.values)
        if (byCategory[category] case final norms?)
          _evaluateCategory(category, norms, input.amounts),
    ];
  }

  CategoryResult _evaluateCategory(
    QuestCategory category,
    List<ItemNorm> norms,
    Map<String, double> amounts,
  ) {
    final items = [
      for (final norm in norms.sortedBy<num>((n) => n.sort))
        ItemResult(norm: norm, amount: amounts[norm.itemId]),
    ];
    final base = rules.categoryBase * norms.first.xpWeight;
    final any = norms.first.anyItem;
    final done = items.where((i) => i.isDone).length;
    final categoryDone = any ? done > 0 : done == items.length;

    // Каждый закрытый пункт даёт свою долю базы: 2 упражнения из 3 — это
    // не ноль. В режиме «любой пункт» достаточно одного.
    final share = any ? (done > 0 ? 1.0 : 0.0) : done / items.length;

    // Бонус только у закрытой категории, иначе выгодно забить на часть норм.
    var bonus = 0;
    if (categoryDone) {
      final overflows = items
          .where((i) => !i.norm.isBedtime)
          .map((i) => math.max(0.0, i.ratio - 1));
      if (overflows.isNotEmpty) {
        final overflow = any ? overflows.max : overflows.average;
        bonus = rules.overflowBonus(base, overflow);
      }
    }
    return CategoryResult(
      category: category,
      items: items,
      baseXp: (base * share).round(),
      bonusXp: bonus,
    );
  }

  /// Штраф назначается за самый проваленный пункт. Сон «переделать» нельзя,
  /// поэтому если провален только он, штраф уходит в первую из остальных.
  _PendingPenalty? _assignPenalty(Day day, List<CategoryResult> categories) {
    final actionable = categories.where(
      (c) => c.category != QuestCategory.vitality,
    );
    final failed = actionable.where((c) => !c.isDone);
    final category =
        minBy(failed, (CategoryResult c) => c.completion) ??
        actionable.firstOrNull;
    if (category == null) return null;
    final item = minBy(
      category.items.where((i) => i.norm.target > 0),
      (ItemResult i) => i.ratio,
    );
    return item == null ? null : _PendingPenalty(item.norm, day);
  }
}

class _PendingPenalty {
  const _PendingPenalty(this.norm, this.failedDay);

  final ItemNorm norm;
  final Day failedDay;

  PenaltyQuest forDay(DayInput input) {
    // Если норма за ночь изменилась, штраф считается от сегодняшней.
    final current =
        input.norms.firstWhereOrNull((n) => n.itemId == norm.itemId) ?? norm;
    return PenaltyQuest(
      norm: current,
      required: penaltyTarget(current),
      amount: input.amounts[norm.itemId] ?? 0,
      failedDay: failedDay,
    );
  }
}

/// Норма плюс 50%. Штучные единицы округляются вверх, километры — нет.
double penaltyTarget(ItemNorm norm) {
  final raw = norm.target * 1.5;
  return norm.unit == 'км' ? raw : raw.ceilToDouble();
}
