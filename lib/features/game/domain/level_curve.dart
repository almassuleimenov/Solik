import 'dart:math' as math;

enum Rank {
  e('E', 1),
  d('D', 10),
  c('C', 25),
  b('B', 40),
  a('A', 55),
  s('S', 75),
  national('National Level', 95);

  const Rank(this.label, this.minLevel);

  final String label;
  final int minLevel;

  /// Короткая форма для узких мест (виджет, шапка).
  String get short => this == national ? 'NL' : label;

  static Rank forLevel(int level) =>
      values.lastWhere((rank) => level >= rank.minLevel);
}

/// Кривая опыта. Настраивается тремя числами: `base + growth * (n-1)^power`.
/// Со значениями по умолчанию сотый уровень требует около 650 тысяч XP:
/// примерно два с половиной года почти идеальных дней.
class LevelCurve {
  const LevelCurve({this.base = 200, this.growth = 55, this.power = 1.2});

  static const maxLevel = 100;

  final double base;
  final double growth;
  final double power;

  /// Сколько XP нужно, чтобы перейти с уровня [level] на следующий.
  int xpToNext(int level) => level >= maxLevel
      ? 0
      : (base + growth * math.pow(level - 1, power)).round();

  LevelProgress progressFor(int totalXp) {
    var level = 1;
    var rest = math.max(0, totalXp);
    while (level < maxLevel && rest >= xpToNext(level)) {
      rest -= xpToNext(level);
      level++;
    }
    return LevelProgress(level: level, xpInto: rest, xpNeeded: xpToNext(level));
  }
}

class LevelProgress {
  const LevelProgress({
    required this.level,
    required this.xpInto,
    required this.xpNeeded,
  });

  final int level;
  final int xpInto;

  /// 0 на максимальном уровне.
  final int xpNeeded;

  Rank get rank => Rank.forLevel(level);
  double get fraction => xpNeeded == 0 ? 1 : xpInto / xpNeeded;
}
