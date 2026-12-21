import 'package:flutter_test/flutter_test.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/game_engine.dart';
import 'package:sistema/features/game/domain/level_curve.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/xp_rules.dart';

const _pushups = ItemNorm(
  itemId: 'pushups',
  category: QuestCategory.strength,
  name: 'Отжимания',
  unit: 'раз',
  target: 30,
);
const _squats = ItemNorm(
  itemId: 'squats',
  category: QuestCategory.strength,
  name: 'Приседания',
  unit: 'раз',
  target: 30,
);
const _solved = ItemNorm(
  itemId: ItemIds.solved,
  category: QuestCategory.agility,
  name: 'Задачи',
  unit: 'задач',
  target: 1,
);
const _bed = ItemNorm(
  itemId: ItemIds.bedtime,
  category: QuestCategory.vitality,
  name: 'Лечь до',
  unit: bedtimeUnit,
  target: 750, // 00:30
);
const _norms = [_pushups, _solved];
const _full = {'pushups': 30.0, ItemIds.solved: 1.0};

final _start = Day(2026, 3, 2);

DayInput _day(
  int offset,
  Map<String, double> amounts, {
  bool rest = false,
  List<ItemNorm> norms = _norms,
}) => DayInput(
  day: _start.addDays(offset),
  norms: norms,
  amounts: amounts,
  isRest: rest,
);

GameSnapshot _replay(List<DayInput> days, {int? today, Map<Day, int>? boss}) =>
    const GameEngine().replay(
      days,
      today: _start.addDays(today ?? days.length - 1),
      bossRewards: boss ?? const {},
    );

void main() {
  group('XP', () {
    test('закрытый день: база категорий и бонус за полный день', () {
      final result = _replay([_day(0, _full)]).days[_start]!;
      expect(result.questXp, 200);
      expect(result.fullDayXp, 100);
      expect(result.isComplete, isTrue);
    });

    test('частично закрытая категория даёт долю базы без бонусов', () {
      final result = _replay([
        _day(0, {'pushups': 300}, norms: [_pushups, _squats]),
      ]).days[_start]!;
      expect(result.questXp, 50);
      expect(result.fullDayXp, 0);
    });

    test('бонус сверх нормы убывает и не превышает половины базы', () {
      const rules = XpRules();
      final twice = rules.overflowBonus(100, 1);
      final thrice = rules.overflowBonus(100, 2);
      expect(twice, 32);
      expect(thrice - twice, lessThan(twice));
      expect(rules.overflowBonus(100, 1000), 50);
      expect(rules.overflowBonus(100, 0), 0);
    });

    test('вес категории масштабирует XP', () {
      const heavy = ItemNorm(
        itemId: ItemIds.solved,
        category: QuestCategory.agility,
        name: 'Задачи',
        unit: 'задач',
        target: 1,
        xpWeight: 2,
      );
      final result = _replay([
        _day(0, {ItemIds.solved: 1}, norms: [heavy]),
      ]);
      expect(result.categoryXp[QuestCategory.agility], 200);
    });

    test('в режиме «любой пункт» хватает одного', () {
      ItemNorm study(String id, double target) => ItemNorm(
        itemId: id,
        category: QuestCategory.intellect,
        name: id,
        unit: 'мин',
        target: target,
        anyItem: true,
      );
      final result = _replay([
        _day(0, {'b': 1}, norms: [study('a', 60), study('b', 1)]),
      ]).days[_start]!;
      expect(result.isComplete, isTrue);
      expect(result.questXp, 100);
    });

    test('награда за босса попадает в свой день', () {
      final result = _replay([_day(0, {})], boss: {_start: 500});
      expect(result.totalXp, 500);
    });
  });

  group('Сон', () {
    test('23:40 раньше 00:30, а 01:00 — позже', () {
      ItemResult bed(int minuteOfDay) => ItemResult(
        norm: _bed,
        amount: minutesAfterNoon(minuteOfDay).toDouble(),
      );
      expect(bed(23 * 60 + 40).isDone, isTrue);
      expect(bed(30).isDone, isTrue);
      expect(bed(60).isDone, isFalse);
      expect(const ItemResult(norm: _bed, amount: null).isDone, isFalse);
    });

    test('минуты от полудня обратимы', () {
      for (var m = 0; m < 1440; m += 7) {
        expect(minuteOfDayFromNoon(minutesAfterNoon(m)), m);
      }
    });
  });

  group('Уровни и ранги', () {
    const curve = LevelCurve();

    test('порог уровня: ровно и на единицу меньше', () {
      expect(curve.progressFor(curve.xpToNext(1) - 1).level, 1);
      expect(curve.progressFor(curve.xpToNext(1)).level, 2);
      expect(curve.progressFor(curve.xpToNext(1)).xpInto, 0);
    });

    test('кривая растёт, потолок — 100', () {
      for (var l = 1; l < 98; l++) {
        expect(curve.xpToNext(l + 1), greaterThan(curve.xpToNext(l)));
      }
      final max = curve.progressFor(1 << 40);
      expect(max.level, 100);
      expect(max.fraction, 1);
    });

    test('отрицательный XP не ломает расчёт', () {
      expect(curve.progressFor(-5).level, 1);
    });

    test('границы рангов', () {
      expect(Rank.forLevel(9), Rank.e);
      expect(Rank.forLevel(10), Rank.d);
      expect(Rank.forLevel(74), Rank.a);
      expect(Rank.forLevel(75), Rank.s);
      expect(Rank.forLevel(100), Rank.national);
    });
  });

  group('Стрик', () {
    test('растёт на закрытых днях, рекорд сохраняется', () {
      final s = _replay([
        _day(0, _full),
        _day(1, _full),
        _day(2, {}),
        _day(3, _full),
      ]);
      expect(s.streak, 1);
      expect(s.bestStreak, 2);
    });

    test('незакрытый сегодняшний день стрик не сбрасывает', () {
      final s = _replay([_day(0, _full), _day(1, {})]);
      expect(s.streak, 1);
      expect(s.days[_start.next]!.isFailed, isFalse);
    });

    test('день отдыха сохраняет стрик и не даёт XP', () {
      final s = _replay([
        _day(0, _full),
        _day(1, _full, rest: true),
        _day(2, _full),
      ]);
      expect(s.streak, 2);
      expect(s.days[_start.next]!.xp, 0);
    });
  });

  group('Штрафной квест', () {
    test('назначается на следующий день за самый проваленный пункт', () {
      final s = _replay([
        _day(0, {'pushups': 20}),
        _day(1, {}),
      ]);
      final penalty = s.days[_start.next]!.penalty!;
      expect(penalty.norm.itemId, ItemIds.solved);
      expect(penalty.required, 2);
      expect(penalty.failedDay, _start);
    });

    test('после закрытого дня штрафа нет', () {
      final s = _replay([_day(0, _full), _day(1, {})]);
      expect(s.days[_start.next]!.penalty, isNull);
    });

    test('выполненный штраф не списывает XP', () {
      final s = _replay([
        _day(0, {}),
        _day(1, {'pushups': 45, ItemIds.solved: 1}),
        _day(2, {}),
      ]);
      final day = s.days[_start.next]!;
      expect(day.penalty!.isDone, isTrue);
      expect(day.penaltyXp, 0);
    });

    test('невыполненный штраф списывается, когда день закончился', () {
      final open = _replay([_day(0, _full), _day(1, {}), _day(2, {})]);
      expect(open.days[_start.addDays(2)]!.penaltyXp, 0);

      final closed = _replay([
        _day(0, _full),
        _day(1, {}),
        _day(2, {}),
        _day(3, {}),
      ]);
      final second = closed.days[_start.addDays(2)]!;
      expect(second.misses, 2);
      // Накоплено 300 XP: уровень 2 и 100 XP внутри него. Штраф 200
      // ограничен сотней, уровень остаётся.
      expect(second.penaltyXp, 100);
      expect(closed.level, 2);
    });

    test('день отдыха переносит штраф на завтра', () {
      final s = _replay([_day(0, {}), _day(1, {}, rest: true), _day(2, {})]);
      expect(s.days[_start.next]!.penalty, isNull);
      expect(s.days[_start.addDays(2)]!.penalty!.failedDay, _start);
    });

    test('за проваленный сон штраф уходит в другую категорию', () {
      final s = _replay([
        _day(0, _full, norms: [..._norms, _bed]),
        _day(1, {}, norms: [..._norms, _bed]),
      ]);
      expect(s.days[_start.next]!.penalty!.norm.itemId, 'pushups');
    });
  });

  test('дни после сегодняшнего не учитываются', () {
    final s = _replay([_day(0, _full), _day(1, _full)], today: 0);
    expect(s.days.length, 1);
    expect(s.streak, 1);
  });
}
