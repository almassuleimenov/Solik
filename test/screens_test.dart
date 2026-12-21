import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';
import 'package:sistema/features/bosses/presentation/bosses_screen.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/presentation/day_screen.dart';
import 'package:sistema/features/history/presentation/month_screen.dart';
import 'package:sistema/features/history/presentation/week_screen.dart';
import 'package:sistema/features/history/presentation/year_screen.dart';
import 'package:sistema/features/profile/presentation/income_screen.dart';
import 'package:sistema/features/profile/presentation/player_screen.dart';
import 'package:sistema/features/reflection/presentation/reflection_screen.dart';
import 'package:sistema/features/settings/presentation/category_screen.dart';
import 'package:sistema/features/settings/presentation/settings_screen.dart';

import 'support.dart';
import 'ui_support.dart';

/// Два с половиной месяца истории: закрытые, частичные, пустые дни и отдых.
Future<(TestApp, World)> seeded() async {
  final app = TestApp(now: DateTime(2026, 1, 12, 9));
  await app.load();
  await app.settings.update(
    (s) => s.copyWith(
      nickname: 'Охотник',
      cfHandle: 'tourist',
      cfRating: () => 1420,
      monthIncomeGoalKzt: 400000,
    ),
  );
  for (var i = 0; i < 68; i++) {
    app.now = DateTime(2026, 1, 12 + i, 21);
    final day = (await app.load()).today;
    if (i == 9 || i == 67) continue;
    if (i == 20) {
      await app.quests.setRest(day, rest: true, limit: 1);
    } else if (i % 11 == 7) {
      await app.add(ItemIds.english, 20);
    } else {
      await app.completeDay(day);
    }
  }
  app.now = DateTime(2026, 3, 21, 18, 40);
  final today = (await app.load()).today;
  await app.add(ItemIds.english, 45);
  await app.add(ItemIds.korean, 20);
  await app.quests.addProblem(
    day: today,
    platform: 'Codeforces',
    title: 'Theatre Square',
    url: 'https://codeforces.com/contest/1/problem/A',
    rating: 1000,
    topic: 'math',
  );
  await app.quests.addIncome(
    day: today,
    amount: 250000,
    currency: 'KZT',
    rateToKzt: 1,
    client: 'Лендинг',
    note: '',
  );
  final month = YearMonth.of(today);
  for (final (title, metric, unit, start, target) in [
    ('Codeforces 1600', BossMetric.cfRating, '', 1200.0, 1600.0),
    ('IELTS 7.0', BossMetric.manual, 'балл', 5.5, 7.0),
  ]) {
    await app.bosses.create(
      title: title,
      metric: metric,
      unit: unit,
      startValue: start,
      targetValue: target,
      period: BossPeriod.month,
      startDate: month.first,
      deadline: month.last,
      rewardXp: 500,
      rewardTitle: 'Охотник на задачи',
    );
  }
  await app.progress.settle(await app.load());
  return (app, await app.load());
}

void main() {
  setUpAll(loadAppFonts);

  const phones = {
    'iphone15': (Size(393, 852), 1.0),
    'iphone_se_large_text': (Size(375, 667), 1.5),
  };
  final screens = <String, Widget Function(World)>{
    'today': (_) => const HomeShell(),
    'year': (_) => const YearScreen(),
    'month': (w) => MonthScreen(month: YearMonth.of(w.today)),
    'week': (w) => WeekScreen(week: IsoWeek.of(w.today)),
    'day': (w) => DayScreen(day: w.today.previous),
    'bosses': (_) => const BossesScreen(),
    'player': (_) => const PlayerScreen(),
    'income': (_) => const IncomeScreen(),
    'settings': (_) => const SettingsScreen(),
    'category': (_) => const CategoryScreen(category: QuestCategory.strength),
    'reflection': (w) => ReflectionScreen.week(IsoWeek.of(w.today)),
  };

  for (final MapEntry(key: phone, value: (size, scale)) in phones.entries) {
    testWidgets('экраны без ошибок вёрстки: $phone', (tester) async {
      usePhone(tester, size);
      final (app, world) = (await tester.runAsync(seeded))!;
      debugDisableShadows = false;
      for (final MapEntry(key: name, value: build) in screens.entries) {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(name),
            overrides: [
              databaseProvider.overrideWithValue(app.db),
              nowProvider.overrideWithValue(() => app.now),
              worldProvider.overrideWithValue(AsyncData(world)),
            ],
            child: MediaQuery.withClampedTextScaling(
              minScaleFactor: scale,
              maxScaleFactor: scale,
              child: themed(build(world)),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull, reason: name);
        await shoot(tester, '${phone}_$name');
        final list = find.byType(Scrollable).hitTestable();
        if (list.evaluate().isNotEmpty) {
          for (var i = 1; i <= 4; i++) {
            await tester.drag(list.first, Offset(0, -size.height * 0.7));
            await tester.pump(const Duration(seconds: 1));
            expect(tester.takeException(), isNull, reason: '$name, низ');
            if (i == 1) await shoot(tester, '${phone}_${name}_2');
          }
        }
      }
      await tester.pumpWidget(const SizedBox());
      debugDisableShadows = true;
    });
  }
}
