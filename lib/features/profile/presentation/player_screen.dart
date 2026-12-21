import 'dart:convert';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/titles.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/profile/presentation/income_screen.dart';
import 'package:sistema/features/quests/presentation/today_screen.dart';
import 'package:sistema/features/settings/presentation/settings_screen.dart';

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) {
      final month = YearMonth.of(world.today);
      final monthIncome = world.incomeKzt(from: month.first, to: month.last);
      final latest = world.titles.sortedBy((t) => t.unlockedOn).lastOrNull;
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              pagePadding,
              16,
              pagePadding,
              40,
            ),
            children: [
              Row(
                children: [
                  PlayerAvatar(world: world, size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(world.settings.nickname, style: SystemText.title),
                        Text(
                          latest?.name ?? 'Титулов пока нет',
                          style: SystemText.small,
                        ),
                      ],
                    ),
                  ),
                  RankBadge(rank: world.game.rank.short),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Уровень ${world.game.level}, ранг ${world.game.rank.label}. '
                'Всего ${formatNumber(world.game.totalXp)} XP, '
                'рекордный стрик ${countDays(world.game.bestStreak)}.',
                style: SystemText.body,
              ),
              const SectionTitle('Статы'),
              _Stats(world: world),
              const SectionTitle('Доход'),
              SystemRow(
                title: formatMonthName(month.month),
                subtitle: world.settings.monthIncomeGoalKzt > 0
                    ? 'Цель ${formatInDefaultCurrency(world, world.settings.monthIncomeGoalKzt)}'
                    : 'Цель не задана',
                value: formatInDefaultCurrency(world, monthIncome),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const IncomeScreen()),
                ),
              ),
              SectionTitle(
                'Титулы',
                trailing: Text(
                  '${world.titles.length}',
                  style: SystemText.data,
                ),
              ),
              _Titles(world: world),
              const SizedBox(height: 24),
              SystemButton(
                label: 'Настройки',
                kind: SystemButtonKind.quiet,
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const SettingsScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({required this.world, required this.size, super.key});

  final World world;
  final double size;

  @override
  Widget build(BuildContext context) {
    final encoded = world.settings.avatarBase64;
    final name = world.settings.nickname.characters;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: SystemColors.surface,
        border: Border.all(color: SystemColors.lineStrong),
      ),
      child: encoded == null
          ? Text(
              name.isEmpty ? '?' : name.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: SystemText.title,
            )
          : Image.memory(
              base64Decode(encoded),
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              semanticLabel: 'Аватар',
              errorBuilder: (_, _, _) => const Icon(Icons.person_outline),
            ),
    );
  }
}

/// Шесть статов на общей шкале: видно, какой отстаёт.
class _Stats extends StatelessWidget {
  const _Stats({required this.world});

  final World world;

  @override
  Widget build(BuildContext context) {
    final stats = {for (final c in QuestCategory.values) c: world.game.stat(c)};
    final top = stats.values.reduce(math.max);
    return Column(
      children: [
        for (final MapEntry(key: category, :value) in stats.entries)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(72),
                    child: Text(category.code, style: SystemText.data),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        Container(height: 8, color: SystemColors.slate),
                        FractionallySizedBox(
                          widthFactor: value / top,
                          child: Container(
                            height: 8,
                            color: SystemColors.water,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(48),
                    child: Text(
                      '$value',
                      textAlign: TextAlign.end,
                      style: SystemText.strong,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.world});

  final World world;

  @override
  Widget build(BuildContext context) {
    final owned = {for (final title in world.titles) title.id};
    final locked = titleCatalog.where((t) => !owned.contains(t.id)).toList()
      ..sort(
        (a, b) =>
            b.progress(world.lifetime).compareTo(a.progress(world.lifetime)),
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final title in world.titles.sortedBy((t) => t.unlockedOn).reversed)
          SystemRow(
            title: title.name,
            subtitle: title.description,
            value: formatDayShort(Day.parse(title.unlockedOn)),
          ),
        for (final title in locked)
          SystemRow(
            title: title.name,
            subtitle: title.description,
            color: SystemColors.muted,
            value: '${(title.progress(world.lifetime) * 100).floor()}%',
          ),
      ],
    );
  }
}
