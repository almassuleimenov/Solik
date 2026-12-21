import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';
import 'package:sistema/features/bosses/presentation/boss_card.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/domain/period_stats.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/history/presentation/day_screen.dart';
import 'package:sistema/features/history/presentation/week_screen.dart';
import 'package:sistema/features/reflection/presentation/reflection_screen.dart';

class MonthScreen extends StatelessWidget {
  const MonthScreen({required this.month, super.key});

  final YearMonth month;

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) {
      final bosses = [
        for (final boss in world.bosses)
          if (!Day.parse(boss.startDate).isAfter(month.last) &&
              !Day.parse(boss.deadline).isBefore(month.first))
            BossProgress.of(boss, world),
      ];
      return Scaffold(
        appBar: AppBar(title: Text(formatMonth(month))),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
          children: [
            _Calendar(world: world, month: month),
            const SizedBox(height: 24),
            StatsBlock(world: world, stats: PeriodStats.of(world, month.days)),
            if (bosses.isNotEmpty) const SectionTitle('Боссы'),
            for (final boss in bosses)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: BossCard(progress: boss),
              ),
            const SectionTitle('Итоги месяца'),
            ReflectionPreview(
              reflection: world.reflections[month.key],
              onOpen: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ReflectionScreen.month(month),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Недели-блоки: номер слева открывает неделю, число — день.
class _Calendar extends StatelessWidget {
  const _Calendar({required this.world, required this.month});

  final World world;
  final YearMonth month;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        children: [
          const SizedBox(width: 48),
          for (final name in weekdayShort)
            Expanded(
              child: Text(
                name,
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: SystemText.dataMuted,
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      for (final week in month.weeks)
        Row(
          children: [
            Semantics(
              button: true,
              label: 'Неделя ${week.number}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WeekScreen(week: week),
                  ),
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Н${week.number}',
                      textScaler: TextScaler.noScaling,
                      style: SystemText.data.copyWith(
                        color: SystemColors.system,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            for (final day in week.days)
              Expanded(
                child: DayCell(
                  day: day,
                  world: world,
                  faded: YearMonth.of(day) != month,
                  onTap: world.game.days.containsKey(day)
                      ? () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => DayScreen(day: day),
                          ),
                        )
                      : null,
                ),
              ),
          ],
        ),
    ],
  );
}
