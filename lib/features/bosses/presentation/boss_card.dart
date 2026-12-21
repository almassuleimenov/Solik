import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/gauge.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';

/// Босс и шкала прогресса. Рамка-уголки только у активных.
class BossCard extends StatelessWidget {
  const BossCard({required this.progress, this.onTap, super.key});

  final BossProgress progress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final boss = progress.boss;
    final status = switch (progress.status) {
      BossStatus.active => 'Осталось ${countDays(progress.daysLeft)}',
      BossStatus.defeated =>
        'Повержен ${formatDayShort(Day.parse(boss.defeatedOn!))}',
      BossStatus.escaped => 'Срок вышел',
    };
    final escaped = progress.status == BossStatus.escaped;
    return InkWell(
      onTap: onTap,
      child: Brackets(
        color: progress.status == BossStatus.active
            ? SystemColors.lineStrong
            : SystemColors.line,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(boss.title, style: SystemText.heading),
            const SizedBox(height: 10),
            Gauge(
              ratio: progress.fraction,
              span: 1,
              height: 20,
              label: 'Прогресс: ${boss.title}',
              color: escaped ? SystemColors.penalty : SystemColors.water,
              dimmed: escaped,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${formatNumber(progress.value)} / '
                    '${formatAmount(boss.targetValue, boss.unit)}',
                    style: SystemText.data,
                  ),
                ),
                Text('+${boss.rewardXp} XP', style: SystemText.data),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              boss.rewardTitle.isEmpty
                  ? status
                  : '$status, титул «${boss.rewardTitle}»',
              style: SystemText.small.copyWith(
                color: escaped ? SystemColors.penaltyText : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
