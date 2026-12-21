import 'dart:math' as math;

import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';

/// Откуда берётся прогресс босса.
enum BossMetric {
  manual('manual', 'Вручную', ''),
  cfRating('cf_rating', 'Рейтинг Codeforces', 'рейтинг'),
  income('income', 'Доход', 'KZT'),
  solved('solved', 'Решённые задачи', 'задач'),
  korean('korean', 'Часы корейского', 'ч'),
  english('english', 'Часы английского', 'ч'),
  study('study', 'Часы учёбы', 'ч'),
  focus('focus', 'Часы над проектами', 'ч'),
  run('run', 'Километры бега', 'км'),
  level('level', 'Уровень Игрока', 'ур.');

  const BossMetric(this.id, this.label, this.unit);

  final String id;
  final String label;
  final String unit;

  static BossMetric byId(String id) =>
      values.firstWhere((m) => m.id == id, orElse: () => manual);

  /// Копится за срок цели (в отличие от рейтинга, который просто есть).
  bool get isAccumulated => this != manual && this != cfRating && this != level;
}

enum BossPeriod {
  month('month', 'Месяц', 1),
  quarter('quarter', 'Квартал', 3),
  year('year', 'Год', 12);

  const BossPeriod(this.id, this.label, this.months);

  final String id;
  final String label;
  final int months;

  static BossPeriod byId(String id) =>
      values.firstWhere((p) => p.id == id, orElse: () => month);

  /// Последний день календарного периода, в который попадает [start].
  Day deadlineFrom(Day start) {
    final lastMonth = ((start.month - 1) ~/ months + 1) * months;
    return lastMonth == 12
        ? Day(start.year, 12, 31)
        : Day(start.year, lastMonth + 1, 1).previous;
  }

  /// Чем дольше цель, тем больше награда.
  int get defaultReward => switch (this) {
    month => 500,
    quarter => 1500,
    year => 5000,
  };
}

enum BossStatus { active, defeated, escaped }

class BossProgress {
  const BossProgress({
    required this.boss,
    required this.value,
    required this.status,
    required this.daysLeft,
  });

  factory BossProgress.of(BossRow boss, World world) {
    final deadline = Day.parse(boss.deadline);
    final status = boss.defeatedOn != null
        ? BossStatus.defeated
        : world.today.isAfter(deadline)
        ? BossStatus.escaped
        : BossStatus.active;
    return BossProgress(
      boss: boss,
      value: _value(boss, world),
      status: status,
      daysLeft: math.max(0, deadline.differenceInDays(world.today)),
    );
  }

  final BossRow boss;
  final double value;
  final BossStatus status;
  final int daysLeft;

  bool get isReached => value >= boss.targetValue;

  double get fraction {
    final span = boss.targetValue - boss.startValue;
    if (span <= 0) return isReached ? 1 : 0;
    return ((value - boss.startValue) / span).clamp(0.0, 1.0);
  }

  static double _value(BossRow boss, World world) {
    final from = Day.parse(boss.startDate);
    final to = Day.parse(boss.deadline);
    double hours(String item) => world.totalOf(item, from: from, to: to) / 60;
    return switch (BossMetric.byId(boss.metric)) {
      BossMetric.manual => boss.manualValue,
      BossMetric.cfRating =>
        (world.settings.cfRating ?? boss.startValue).toDouble(),
      BossMetric.income => world.incomeKzt(from: from, to: to),
      BossMetric.solved => world.totalOf(ItemIds.solved, from: from, to: to),
      BossMetric.korean => hours(ItemIds.korean),
      BossMetric.english => hours(ItemIds.english),
      BossMetric.study => hours(ItemIds.studyMinutes),
      BossMetric.focus => hours(ItemIds.focusMinutes),
      BossMetric.run => world.totalOf(ItemIds.runKm, from: from, to: to),
      BossMetric.level => world.game.level.toDouble(),
    };
  }
}
