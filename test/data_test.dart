import 'package:flutter_test/flutter_test.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/history/domain/period_stats.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';

import 'stream_helper.dart';
import 'support.dart';

void main() {
  group('Дни и снимки норм', () {
    test('пропущенные дни появляются сами и считаются проваленными', () async {
      final app = TestApp();
      final first = (await app.load()).today;
      app.now = DateTime(2026, 3, 6, 12);
      final world = await app.load();
      expect(world.days.length, 5);
      expect(world.game.days[first.next]!.isFailed, isTrue);
      expect(world.todayResult.penalty, isNotNull);
    });

    test('запись в 02:00 попадает в предыдущий день', () async {
      final app = TestApp(now: DateTime(2026, 3, 3, 2));
      await app.add('pushups', 10);
      final world = await app.load();
      expect(world.today, Day(2026, 3, 2));
      expect(world.amountsOf(Day(2026, 3, 2))['pushups'], 10);
    });

    test('новая норма меняет сегодня, но не прошлые дни', () async {
      final app = TestApp();
      final first = (await app.load()).today;
      app.now = DateTime(2026, 3, 3, 12);
      final today = (await app.load()).today;
      await app.settings.updateItem(
        'pushups',
        QuestItemsCompanion(target: val(100)),
        today,
      );
      final world = await app.load();
      double target(Day day) =>
          world.norms[day]!.firstWhere((n) => n.itemId == 'pushups').target;
      expect(target(first), 30);
      expect(target(today), 100);
    });

    test('выключенная категория исчезает из сегодняшнего дня', () async {
      final app = TestApp();
      final today = (await app.load()).today;
      await app.settings.updateCategory(
        QuestCategory.wealth,
        CategoriesCompanion(enabled: val(false)),
        today,
      );
      final world = await app.load();
      expect(
        world.todayResult.categories.map((c) => c.category),
        isNot(contains(QuestCategory.wealth)),
      );
    });

    test('переход через Новый год и 04:00', () async {
      final app = TestApp(now: DateTime(2026, 12, 31, 20));
      await app.load();
      app.now = DateTime(2027, 1, 1, 3, 59);
      expect((await app.load()).today, Day(2026, 12, 31));
      app.now = DateTime(2027, 1, 1, 4);
      final world = await app.load();
      expect(world.today, Day(2027, 1, 1));
      expect(world.days.length, 2);
    });
  });

  group('Записи', () {
    test('полностью закрытый день', () async {
      final app = TestApp();
      final today = (await app.load()).today;
      await app.completeDay(today);
      final world = await app.load();
      expect(world.todayResult.isComplete, isTrue);
      expect(world.game.streak, 1);
      expect(world.todayResult.xp, 700);
    });

    test('одна задача Codeforces не засчитывается дважды', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      Future<void> add(String url) =>
          app.quests.addProblem(day: day, platform: 'Codeforces', url: url);
      await add('https://codeforces.com/contest/1700/problem/A');
      await expectLater(
        add('https://codeforces.com/problemset/problem/1700/A'),
        throwsA(isA<DuplicateEntryException>()),
      );
      expect((await app.load()).entries.length, 1);
    });

    test('задачи без ссылки не считаются дублями', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      await app.quests.addProblem(day: day, platform: 'AtCoder', title: 'A');
      await app.quests.addProblem(day: day, platform: 'AtCoder', title: 'A');
      expect((await app.load()).entries.length, 2);
    });

    test('лимит отдыха — один день в ISO-неделю', () async {
      final app = TestApp();
      final day = (await app.load()).today; // Понедельник.
      await app.quests.setRest(day, rest: true, limit: 1);
      await expectLater(
        app.quests.setRest(day.addDays(6), rest: true, limit: 1),
        throwsA(isA<RestLimitException>()),
      );
      await app.quests.setRest(day.addDays(7), rest: true, limit: 1);
      // Повторная отметка того же дня лимит не тратит.
      await app.quests.setRest(day, rest: true, limit: 1);
    });

    test('заранее отмеченный отдых получает нормы, когда наступает', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      await app.quests.setRest(day.next, rest: true, limit: 1);
      app.now = DateTime(2026, 3, 3, 12);
      final world = await app.load();
      expect(world.todayResult.isRest, isTrue);
      expect(world.norms[world.today], isNotEmpty);
    });

    test('заметка не стирает отметку отдыха', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      await app.quests.setRest(day, rest: true, limit: 1);
      await app.quests.setNote(day, 'Мысль дня');
      final row = (await app.load()).days[day]!;
      expect(row.note, 'Мысль дня');
      expect(row.isRest, isTrue);
    });

    test('сон: подъём раньше отбоя отвергается', () {
      final app = TestApp();
      expect(
        () => app.quests.logSleep(
          bedAt: DateTime(2026, 3, 2, 8),
          wakeAt: DateTime(2026, 3, 2, 7),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Агрегаты', () {
    test('неделя, месяц и год складываются из дней', () async {
      final app = TestApp(now: DateTime(2026, 3, 30, 12));
      final start = (await app.load()).today; // Понедельник, W14.
      await app.completeDay(start);
      app.now = DateTime(2026, 4, 2, 12);
      final april = (await app.load()).today;
      await app.completeDay(april);
      await app.quests.addIncome(
        day: april,
        amount: 100,
        currency: 'USD',
        rateToKzt: 500,
      );
      final world = await app.load();

      final week = PeriodStats.of(world, IsoWeek.of(start).days);
      expect(week.completed, 2);
      expect(week.failed, 2);
      expect(week.total(ItemIds.solved), 4);
      expect(week.incomeKzt, 50000);
      expect(week.averageSleep, const Duration(hours: 8));

      final march = PeriodStats.of(world, const YearMonth(2026, 3).days);
      final aprilStats = PeriodStats.of(world, const YearMonth(2026, 4).days);
      expect(march.completed, 1);
      expect(march.incomeKzt, 0);
      expect(aprilStats.completed, 1);
      expect(march.xp + aprilStats.xp, week.xp);

      final year = PeriodStats.of(world, Day(2026, 1, 1).to(Day(2026, 12, 31)));
      expect(year.xp, world.game.totalXp);
    });

    test('пустой период не падает', () async {
      final world = await TestApp().load();
      final stats = PeriodStats.of(world, const YearMonth(2020, 1).days);
      expect(stats.xp, 0);
      expect(stats.averageSleep, isNull);
    });
  });

  group('Достижения', () {
    test('каждое событие сообщается один раз', () async {
      final app = TestApp();
      await app.completeDay((await app.load()).today);
      final events = await app.progress.settle(await app.load());
      expect(events.whereType<TitleEvent>().single.name, 'Пробудившийся');
      expect(events.whereType<LevelUpEvent>(), hasLength(1));
      expect(await app.progress.settle(await app.load()), isEmpty);
    });

    test('босс повержен: XP, титул и событие', () async {
      final app = TestApp();
      final today = (await app.load()).today;
      await app.bosses.create(
        title: '3 задачи за месяц',
        metric: BossMetric.solved,
        unit: 'задач',
        startValue: 0,
        targetValue: 3,
        period: BossPeriod.month,
        startDate: today,
        deadline: BossPeriod.month.deadlineFrom(today),
        rewardXp: 500,
        rewardTitle: 'Истребитель',
      );
      await app.add(ItemIds.solved, 2);
      expect(await app.progress.settle(await app.load()), isEmpty);
      await app.add(ItemIds.solved, 1);
      final before = await app.load();
      final events = await app.progress.settle(before);
      expect(events.whereType<BossDefeatedEvent>(), hasLength(1));
      final after = await app.load();
      expect(after.game.totalXp - before.game.totalXp, 500);
      expect(after.titles.map((t) => t.name), contains('Истребитель'));
    });

    test('босс с истёкшим сроком не побеждается задним числом', () async {
      final app = TestApp(now: DateTime(2026, 3, 31, 12));
      final today = (await app.load()).today;
      await app.bosses.create(
        title: 'IELTS 7.0',
        metric: BossMetric.manual,
        unit: 'балл',
        startValue: 6,
        targetValue: 7,
        period: BossPeriod.month,
        startDate: today,
        deadline: today,
        rewardXp: 500,
      );
      app.now = DateTime(2026, 4, 1, 12);
      await app.bosses.setManualValue(1, 7);
      final world = await app.load();
      final events = await app.progress.settle(world);
      expect(events.whereType<BossDefeatedEvent>(), isEmpty);
      final progress = BossProgress.of(world.bosses.single, world);
      expect(progress.status, BossStatus.escaped);
    });

    test('сроки: месяц, квартал, год', () {
      final day = Day(2028, 2, 10);
      expect(BossPeriod.month.deadlineFrom(day), Day(2028, 2, 29));
      expect(BossPeriod.quarter.deadlineFrom(day), Day(2028, 3, 31));
      expect(BossPeriod.year.deadlineFrom(day), Day(2028, 12, 31));
      expect(
        BossPeriod.quarter.deadlineFrom(Day(2026, 11, 5)),
        Day(2026, 12, 31),
      );
    });
  });

  test('watch отдаёт новый срез после записи', () async {
    final app = TestApp();
    final worlds = StreamIteratorHelper(app.worlds.watch());
    expect((await worlds.next()).entries, isEmpty);
    await app.quests.addEntry(
      day: Day(2026, 3, 2),
      itemId: 'pushups',
      category: QuestCategory.strength,
      amount: 5,
    );
    expect(
      (await worlds.until((w) => w.entries.isNotEmpty)).entries,
      hasLength(1),
    );
    await worlds.cancel();
  });

  test('сброс стирает прогресс и сохраняет настройки', () async {
    final app = TestApp();
    await app.completeDay((await app.load()).today);
    await app.settings.update((s) => s.copyWith(nickname: 'Тень'));
    await app.settings.resetProgress();
    final world = await app.load();
    expect(world.game.totalXp, 0);
    expect(world.entries, isEmpty);
    expect(world.settings.nickname, 'Тень');
    expect(world.items, isNotEmpty);
  });
}
