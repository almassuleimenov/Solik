import 'package:sistema/features/game/domain/level_curve.dart';

/// Накопленные показатели, по которым выдаются титулы.
class LifetimeStats {
  const LifetimeStats({
    this.level = 1,
    this.bestStreak = 0,
    this.completedDays = 0,
    this.solved = 0,
    this.languageMinutes = 0,
    this.studyMinutes = 0,
    this.focusMinutes = 0,
    this.runKm = 0,
    this.incomeKzt = 0,
    this.earlyNights = 0,
    this.bosses = 0,
  });

  final int level;
  final int bestStreak;
  final int completedDays;
  final double solved;
  final double languageMinutes;
  final double studyMinutes;
  final double focusMinutes;
  final double runKm;
  final double incomeKzt;
  final int earlyNights;
  final int bosses;
}

class TitleDefinition {
  const TitleDefinition(
    this.id,
    this.name,
    this.description,
    this.goal,
    this.value,
  );

  final String id;
  final String name;
  final String description;
  final num goal;
  final num Function(LifetimeStats stats) value;

  bool isEarned(LifetimeStats stats) => value(stats) >= goal;
  double progress(LifetimeStats stats) =>
      (value(stats) / goal).clamp(0, 1).toDouble();
}

/// Встроенные титулы. id не менять: по ним хранятся уже полученные.
final titleCatalog = <TitleDefinition>[
  TitleDefinition(
    'first_day',
    'Пробудившийся',
    'Закрыть первый день полностью',
    1,
    (s) => s.completedDays,
  ),
  TitleDefinition(
    'streak_7',
    'Несломленный',
    'Стрик 7 дней',
    7,
    (s) => s.bestStreak,
  ),
  TitleDefinition(
    'streak_30',
    'Неудержимый',
    'Стрик 30 дней',
    30,
    (s) => s.bestStreak,
  ),
  TitleDefinition(
    'streak_100',
    'Монарх дисциплины',
    'Стрик 100 дней',
    100,
    (s) => s.bestStreak,
  ),
  TitleDefinition(
    'solved_100',
    'Искатель решений',
    '100 решённых задач',
    100,
    (s) => s.solved,
  ),
  TitleDefinition(
    'solved_500',
    'Охотник за задачами',
    '500 решённых задач',
    500,
    (s) => s.solved,
  ),
  TitleDefinition(
    'lang_100h',
    'Полиглот',
    '100 часов языков',
    6000,
    (s) => s.languageMinutes,
  ),
  TitleDefinition(
    'study_100h',
    'Архивариус',
    '100 часов учёбы',
    6000,
    (s) => s.studyMinutes,
  ),
  TitleDefinition(
    'focus_100h',
    'Архитектор',
    '100 часов работы над проектами',
    6000,
    (s) => s.focusMinutes,
  ),
  TitleDefinition(
    'income_1m',
    'Первый миллион',
    'Доход 1 000 000 KZT',
    1000000,
    (s) => s.incomeKzt,
  ),
  TitleDefinition(
    'run_100',
    'Быстрее тени',
    '100 километров бега',
    100,
    (s) => s.runKm,
  ),
  TitleDefinition(
    'sleep_30',
    'Хранитель рассвета',
    '30 раз лечь вовремя',
    30,
    (s) => s.earlyNights,
  ),
  TitleDefinition(
    'boss_1',
    'Победитель босса',
    'Победить первого босса',
    1,
    (s) => s.bosses,
  ),
  TitleDefinition(
    'boss_10',
    'Зачистка подземелья',
    'Победить 10 боссов',
    10,
    (s) => s.bosses,
  ),
  TitleDefinition(
    'rank_s',
    'Охотник S-ранга',
    'Достичь ранга S',
    Rank.s.minLevel,
    (s) => s.level,
  ),
];
