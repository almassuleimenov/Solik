import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/history/domain/period_stats.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/history/presentation/day_screen.dart';
import 'package:sistema/features/reflection/presentation/reflection_screen.dart';

class WeekScreen extends StatelessWidget {
  const WeekScreen({required this.week, super.key});

  final IsoWeek week;

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) => Scaffold(
      appBar: AppBar(title: Text('Неделя ${week.number}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
        children: [
          Text(formatWeekRange(week), style: SystemText.small),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (index, day) in week.days.indexed)
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        weekdayShort[index],
                        textScaler: TextScaler.noScaling,
                        style: SystemText.dataMuted,
                      ),
                      DayCell(
                        day: day,
                        world: world,
                        onTap: world.game.days.containsKey(day)
                            ? () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => DayScreen(day: day),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          StatsBlock(world: world, stats: PeriodStats.of(world, week.days)),
          const SectionTitle('Рефлексия'),
          ReflectionPreview(
            reflection: world.reflections[week.key],
            onOpen: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ReflectionScreen.week(week),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
