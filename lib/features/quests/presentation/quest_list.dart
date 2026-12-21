import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/gauge.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/quests/presentation/log_sheet.dart';

/// Квесты одного дня. Нажатие на пункт открывает запись.
class QuestList extends StatelessWidget {
  const QuestList({required this.world, required this.day, super.key});

  final World world;
  final Day day;

  @override
  Widget build(BuildContext context) {
    final categories = world.game.days[day]?.categories ?? const [];
    if (categories.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Text(
          'Все категории выключены. Включи нужные в настройках Игрока.',
          style: SystemText.body,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final result in categories)
          _CategoryBlock(world: world, day: day, result: result),
      ],
    );
  }
}

class _CategoryBlock extends StatelessWidget {
  const _CategoryBlock({
    required this.world,
    required this.day,
    required this.result,
  });

  final World world;
  final Day day;
  final CategoryResult result;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        result.category.label,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              result.isDone ? '+${result.xp} XP' : result.category.code,
              style: SystemText.data.copyWith(
                color: result.isDone ? SystemColors.system : SystemColors.muted,
              ),
            ),
            if (result.isDone) ...[
              const SizedBox(width: 6),
              const Icon(
                Icons.check,
                size: 18,
                color: SystemColors.system,
                semanticLabel: 'Выполнено',
              ),
            ],
          ],
        ),
      ),
      if (result.anyItem && result.items.length > 1 && !result.isDone)
        Text('Достаточно одного пункта', style: SystemText.small),
      for (final item in result.items)
        _ItemRow(world: world, day: day, item: item, muted: result.isDone),
    ],
  );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.world,
    required this.day,
    required this.item,
    required this.muted,
  });

  final World world;
  final Day day;
  final ItemResult item;

  /// Категория уже закрыта: пункт больше не требует внимания.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final norm = item.norm;
    final sleep = world.sleeps[day];
    final (title, value) = norm.isBedtime
        ? (
            'Лечь до ${formatAmount(norm.target, norm.unit)}',
            sleep == null ? 'не записан' : 'отбой в ${formatTime(sleep.bedAt)}',
          )
        : (
            norm.name,
            '${formatNumber(item.amount ?? 0)} / '
                '${formatAmount(norm.target, norm.unit)}',
          );
    return InkWell(
      onTap: () => showLogSheet(context, world: world, day: day, norm: norm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: SystemText.body)),
                const SizedBox(width: 12),
                Text(value, style: SystemText.data),
                const SizedBox(width: 10),
                Icon(
                  Icons.add,
                  size: 20,
                  color: muted ? SystemColors.muted : SystemColors.system,
                  semanticLabel: 'Записать',
                ),
              ],
            ),
            if (!norm.isBedtime) ...[
              const SizedBox(height: 6),
              Gauge(ratio: item.ratio, label: norm.name),
            ],
          ],
        ),
      ),
    );
  }
}
