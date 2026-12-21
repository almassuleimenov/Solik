import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/domain/period_stats.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/history/presentation/month_screen.dart';

/// Год: тепловая карта всех дней, итоги и двенадцать месяцев.
class YearScreen extends StatefulWidget {
  const YearScreen({super.key});

  @override
  State<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends State<YearScreen> {
  int? _year;

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) {
      final year = _year ?? world.today.year;
      final first = Day(year, 1, 1);
      final last = Day(year, 12, 31);
      final stats = PeriodStats.of(world, first.to(last));
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Предыдущий год',
                    onPressed: year > world.firstDay.year
                        ? () => setState(() => _year = year - 1)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      '$year',
                      textAlign: TextAlign.center,
                      style: SystemText.title,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Следующий год',
                    onPressed: year < world.today.year
                        ? () => setState(() => _year = year + 1)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _Heatmap(
                world: world,
                year: year,
                onMonth: (month) => _openMonth(context, month),
              ),
              const SizedBox(height: 24),
              StatsBlock(world: world, stats: stats),
              const SectionTitle('Месяцы'),
              for (var month = 1; month <= 12; month++)
                _MonthRow(
                  world: world,
                  month: YearMonth(year, month),
                  onTap: () => _openMonth(context, YearMonth(year, month)),
                ),
            ],
          ),
        ),
      );
    },
  );

  void _openMonth(BuildContext context, YearMonth month) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => MonthScreen(month: month)),
  );
}

/// Недели — столбцы, дни недели — строки. Нажатие открывает месяц.
class _Heatmap extends StatelessWidget {
  const _Heatmap({
    required this.world,
    required this.year,
    required this.onMonth,
  });

  final World world;
  final int year;
  final ValueChanged<YearMonth> onMonth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final start = IsoWeek.of(Day(year, 1, 1)).monday;
      final weeks = Day(year, 12, 31).differenceInDays(start) ~/ 7 + 1;
      final cell = constraints.maxWidth / weeks;
      return Semantics(
        label: 'Карта дней за $year год. Подробности в списке месяцев ниже',
        child: GestureDetector(
          onTapUp: (details) {
            final week = (details.localPosition.dx / cell).floor();
            final day = start.addDays(week.clamp(0, weeks - 1) * 7 + 3);
            if (day.year == year) onMonth(YearMonth.of(day));
          },
          child: CustomPaint(
            size: Size(constraints.maxWidth, cell * 7),
            painter: _HeatmapPainter(
              world: world,
              year: year,
              start: start,
              cell: cell,
            ),
          ),
        ),
      );
    },
  );
}

class _HeatmapPainter extends CustomPainter {
  const _HeatmapPainter({
    required this.world,
    required this.year,
    required this.start,
    required this.cell,
  });

  final World world;
  final int year;
  final Day start;
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    for (final day in Day(year, 1, 1).to(Day(year, 12, 31))) {
      final index = day.differenceInDays(start);
      final rect = Rect.fromLTWH(
        (index ~/ 7) * cell,
        (index % 7) * cell,
        cell - 1.2,
        cell - 1.2,
      );
      canvas.drawRect(rect, Paint()..color = dayColor(world.game.days[day]));
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      old.world != world || old.year != year || old.cell != cell;
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.world,
    required this.month,
    required this.onTap,
  });

  final World world;
  final YearMonth month;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stats = PeriodStats.of(world, month.days);
    final lived = stats.days.isNotEmpty;
    return SystemRow(
      title: formatMonthName(month.month),
      subtitle: lived ? 'Закрыто ${countDays(stats.completed)}' : null,
      value: lived ? '${formatNumber(stats.xp)} XP' : null,
      color: lived ? null : SystemColors.muted,
      trailing: lived ? null : const SizedBox.shrink(),
      onTap: lived ? onTap : null,
    );
  }
}
