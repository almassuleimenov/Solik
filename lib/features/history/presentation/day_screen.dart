import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/quests/presentation/entry_list.dart';
import 'package:sistema/features/quests/presentation/quest_list.dart';
import 'package:sistema/features/quests/presentation/today_screen.dart';

/// Любой прожитый день. Забытое можно дописать: XP и стрик пересчитаются.
class DayScreen extends StatelessWidget {
  const DayScreen({required this.day, super.key});

  final Day day;

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) {
      final result = world.game.days[day];
      return Scaffold(
        appBar: AppBar(title: Text(formatDayLong(day))),
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
          children: [
            if (result != null) ...[
              Text('${formatNumber(result.xp)} XP', style: SystemText.display),
              const SizedBox(height: 4),
              Text(_summary(result), style: SystemText.small),
            ],
            QuestList(world: world, day: day),
            EntryList(day: day),
            NoteField(
              key: ValueKey(day),
              day: day,
              initial: world.days[day]?.note ?? '',
            ),
          ],
        ),
      );
    },
  );

  static String _summary(DayResult result) => [
    'День ${dayStatus(result)}.',
    if (result.fullDayXp > 0) 'Бонус за полный день ${result.fullDayXp} XP.',
    if (result.bossXp > 0) 'Награда за босса ${result.bossXp} XP.',
    if (result.penalty case final penalty?)
      penalty.isDone
          ? 'Штраф отработан.'
          : 'Штраф: ${penalty.norm.name}, '
                '${formatAmount(penalty.required, penalty.norm.unit)}.',
    if (result.penaltyXp > 0) 'Списано ${result.penaltyXp} XP.',
  ].join(' ');
}
