import 'package:collection/collection.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/game_engine.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/titles.dart';
import 'package:sistema/features/settings/domain/app_settings.dart';

/// Неизменяемый срез всех данных приложения вместе с посчитанной игрой.
///
/// Экраны читают только его. Записей у одного человека за годы набирается
/// несколько десятков тысяч, поэтому держать их в памяти дешевле, чем
/// поддерживать десяток согласованных запросов.
class World {
  World({
    required this.today,
    required this.settings,
    required this.categories,
    required this.items,
    required this.days,
    required this.norms,
    required this.entries,
    required this.incomes,
    required this.sleeps,
    required this.subjects,
    required this.projects,
    required this.bosses,
    required this.titles,
    required this.reflections,
    GameEngine engine = const GameEngine(),
  }) : entriesByDay = groupBy(entries, (EntryRow e) => Day.parse(e.date)),
       incomesByDay = groupBy(incomes, (IncomeRow i) => Day.parse(i.date)) {
    game = engine.replay(
      [
        for (final row in days.entries)
          DayInput(
            day: row.key,
            norms: norms[row.key] ?? const [],
            amounts: amountsOf(row.key),
            isRest: row.value.isRest,
          ),
      ],
      today: today,
      bossRewards: {
        for (final MapEntry(:key, :value) in groupBy(
          bosses.where((b) => b.defeatedOn != null),
          (BossRow b) => Day.parse(b.defeatedOn!),
        ).entries)
          key: value.map((b) => b.rewardXp).sum,
      },
    );
  }

  final Day today;
  final AppSettings settings;
  final List<CategoryRow> categories;
  final List<QuestItemRow> items;
  final Map<Day, DayRow> days;
  final Map<Day, List<ItemNorm>> norms;
  final List<EntryRow> entries;
  final List<IncomeRow> incomes;
  final Map<Day, SleepRow> sleeps;
  final List<SubjectRow> subjects;
  final List<ProjectRow> projects;
  final List<BossRow> bosses;
  final List<TitleRow> titles;
  final Map<String, ReflectionRow> reflections;

  final Map<Day, List<EntryRow>> entriesByDay;
  final Map<Day, List<IncomeRow>> incomesByDay;
  late final GameSnapshot game;

  GameClock get clock => GameClock(dayEndMinutes: settings.dayEndMinutes);
  DayResult get todayResult => game.days[today]!;
  Day get firstDay => days.keys.min;

  /// Сделано за день по пунктам, включая сон.
  Map<String, double> amountsOf(Day day) {
    final result = <String, double>{};
    for (final entry in entriesByDay[day] ?? const <EntryRow>[]) {
      result.update(
        entry.itemId,
        (sum) => sum + entry.amount,
        ifAbsent: () => entry.amount,
      );
    }
    if (sleeps[day] case final sleep?) {
      result[ItemIds.bedtime] = bedtimeAmount(sleep.bedAt);
    }
    return result;
  }

  double totalOf(String itemId, {Day? from, Day? to}) => entries
      .where((e) => e.itemId == itemId && _inRange(e.date, from, to))
      .map((e) => e.amount)
      .sum;

  double incomeKzt({Day? from, Day? to}) =>
      incomes.where((i) => _inRange(i.date, from, to)).map(incomeInKzt).sum;

  // ISO-даты сравниваются как строки: разбирать их в цикле незачем.
  static bool _inRange(String iso, Day? from, Day? to) =>
      (from == null || iso.compareTo(from.iso) >= 0) &&
      (to == null || iso.compareTo(to.iso) <= 0);

  late final LifetimeStats lifetime = LifetimeStats(
    level: game.level,
    bestStreak: game.bestStreak,
    completedDays: game.completedDays,
    solved: totalOf(ItemIds.solved),
    languageMinutes: totalOf(ItemIds.korean) + totalOf(ItemIds.english),
    studyMinutes: totalOf(ItemIds.studyMinutes),
    focusMinutes: totalOf(ItemIds.focusMinutes),
    runKm: totalOf(ItemIds.runKm),
    incomeKzt: incomeKzt(),
    earlyNights: game.days.values
        .where(
          (d) => d.categories.any(
            (c) => c.category == QuestCategory.vitality && c.isDone,
          ),
        )
        .length,
    bosses: bosses.where((b) => b.defeatedOn != null).length,
  );
}

double incomeInKzt(IncomeRow income) =>
    income.amountMinor / 100 * income.rateToKzt;

/// Время отбоя в минутах от полудня. Отбой между полуднем и 18:00 — это
/// конец бессонной ночи, а не «очень рано», поэтому он считается самым поздним.
double bedtimeAmount(DateTime bedAt) {
  final minutes = minutesAfterNoon(bedAt.hour * 60 + bedAt.minute);
  return (minutes < 6 * 60 ? minutes + 24 * 60 : minutes).toDouble();
}
