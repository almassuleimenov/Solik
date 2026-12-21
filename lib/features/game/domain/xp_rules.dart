import 'dart:math' as math;

/// Весь баланс опыта в одном месте. Уровень и история пересчитываются из
/// дневных данных, поэтому изменение чисел здесь меняет и прошлый прогресс.
class XpRules {
  const XpRules({
    this.categoryBase = 100,
    this.fullDayBonus = 100,
    this.maxOverflowShare = 0.5,
    this.penaltyBase = 100,
  });

  /// XP за закрытую категорию при весе 1.
  final int categoryBase;

  /// Бонус за полностью закрытый день.
  final int fullDayBonus;

  /// Предел бонуса сверх нормы как доля от базы категории.
  final double maxOverflowShare;

  final int penaltyBase;

  /// Бонус сверх нормы с убывающей отдачей. [overflow] = 1 означает «сделано
  /// вдвое больше нормы». Функция насыщается, и фармить одну категорию
  /// бессмысленно: две нормы дают 32% базы, десять — не больше 50%.
  int overflowBonus(double base, double overflow) {
    if (overflow <= 0) return 0;
    return (base * maxOverflowShare * (1 - math.exp(-overflow))).round();
  }

  /// Штраф растёт с каждым пропущенным подряд днём, но не бесконечно.
  int penalty(int consecutiveMisses) =>
      penaltyBase * consecutiveMisses.clamp(1, 3);
}
