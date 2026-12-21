import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/domain/period_stats.dart';

/// Цвет дня на карте: чем полнее день, тем плотнее вода.
Color dayColor(DayResult? result) {
  if (result == null) return SystemColors.surface;
  if (result.isComplete) return SystemColors.system;
  if (result.isRest) return SystemColors.lineStrong;
  final completion = result.completion;
  if (completion == 0) {
    return result.isFailed
        ? SystemColors.penalty.withValues(alpha: 0.45)
        : SystemColors.slate;
  }
  return SystemColors.water.withValues(alpha: 0.35 + completion * 0.65);
}

String dayStatus(DayResult? result) {
  if (result == null) return 'нет данных';
  if (result.isRest) return 'отдых';
  if (result.isComplete) return 'закрыт';
  final share = '${result.doneCount} из ${result.categories.length}';
  return result.isOpen ? 'идёт, $share' : 'не закрыт, $share';
}

/// Блок дня с числом. Состояние передано цветом и формой, а не только цветом:
/// у закрытого дня светлая заливка, у отдыха — точка.
class DayCell extends StatelessWidget {
  const DayCell({
    required this.day,
    required this.world,
    this.onTap,
    this.faded = false,
    super.key,
  });

  final Day day;
  final World world;
  final VoidCallback? onTap;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final result = world.game.days[day];
    final isToday = day == world.today;
    final light = result?.isComplete ?? false;
    return Semantics(
      button: onTap != null,
      label: '${formatDayLong(day)}, ${dayStatus(result)}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Opacity(
            opacity: faded ? 0.35 : 1,
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dayColor(result),
                borderRadius: BorderRadius.circular(2),
                border: isToday
                    ? Border.all(color: SystemColors.ink, width: 2)
                    : null,
              ),
              child: Text(
                (result?.isRest ?? false) ? '${day.day}·' : '${day.day}',
                textScaler: TextScaler.noScaling,
                style: SystemText.data.copyWith(
                  color: light
                      ? SystemColors.background
                      : result == null
                      ? SystemColors.muted
                      : SystemColors.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Итоги периода: строки «показатель — значение» и выполнение по категориям.
class StatsBlock extends StatelessWidget {
  const StatsBlock({required this.world, required this.stats, super.key});

  final World world;
  final PeriodStats stats;

  @override
  Widget build(BuildContext context) {
    final totals = [
      for (final item in world.items)
        if (stats.total(item.id) > 0)
          (item.name, _total(stats.total(item.id), item.unit)),
      if (stats.incomeKzt > 0)
        ('Доход', formatInDefaultCurrency(world, stats.incomeKzt)),
      if (stats.averageSleep case final sleep?)
        ('Сон в среднем', formatDuration(sleep)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${formatNumber(stats.xp)} XP', style: SystemText.display),
        const SizedBox(height: 4),
        Text(
          'Закрыто ${countDays(stats.completed)}, '
          'пропущено ${stats.failed}, отдых ${stats.rest}',
          style: SystemText.small,
        ),
        if (stats.completion.isNotEmpty) ...[
          const SizedBox(height: 20),
          for (final category in QuestCategory.values)
            if (stats.completion[category] case final value?)
              CompletionRow(label: category.label, value: value),
        ],
        if (totals.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final (name, value) in totals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(child: Text(name, style: SystemText.body)),
                  Text(value, style: SystemText.data),
                ],
              ),
            ),
        ],
      ],
    );
  }

  static String _total(double value, String unit) => unit == 'мин'
      ? formatDuration(Duration(minutes: value.round()))
      : formatAmount(value, unit);
}

String formatInDefaultCurrency(World world, double kzt) {
  final currency = world.settings.currency;
  return formatMoney(kzt / world.settings.rateToKzt(currency), currency);
}

class CompletionRow extends StatelessWidget {
  const CompletionRow({required this.label, required this.value, super.key});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: SystemText.body)),
              Text('${(value * 100).round()}%', style: SystemText.data),
            ],
          ),
          const SizedBox(height: 4),
          Stack(
            children: [
              Container(height: 6, color: SystemColors.slate),
              FractionallySizedBox(
                widthFactor: value.clamp(0, 1),
                child: Container(
                  height: 6,
                  color: value >= 1 ? SystemColors.system : SystemColors.water,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
