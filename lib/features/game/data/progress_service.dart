import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';
import 'package:sistema/features/game/domain/level_curve.dart';
import 'package:sistema/features/game/domain/titles.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

/// Событие, о котором Система сообщает немедленно.
sealed class SystemEvent {
  const SystemEvent();
}

final class LevelUpEvent extends SystemEvent {
  const LevelUpEvent(this.level);
  final int level;
}

final class RankUpEvent extends SystemEvent {
  const RankUpEvent(this.rank);
  final Rank rank;
}

final class TitleEvent extends SystemEvent {
  const TitleEvent(this.name, this.description);
  final String name;
  final String description;
}

final class BossDefeatedEvent extends SystemEvent {
  const BossDefeatedEvent(this.title, this.rewardXp);
  final String title;
  final int rewardXp;
}

/// Вчерашний день провален. [lostXp] больше нуля, если провален и штраф.
final class DayFailedEvent extends SystemEvent {
  const DayFailedEvent({
    required this.lostXp,
    required this.penaltyIgnored,
    required this.misses,
  });

  final int lostXp;
  final bool penaltyIgnored;
  final int misses;
}

/// Фиксирует достижения, которые должны пережить пересчёт: победы над
/// боссами, титулы и уже показанные поздравления.
class ProgressService {
  ProgressService(this._db, this._settings);

  final AppDatabase _db;
  final SettingsRepository _settings;

  /// Повторный вызов на том же [world] событий не даёт: каждое достижение
  /// записывается в базу до того, как о нём сообщат.
  Future<List<SystemEvent>> settle(World world) => _db.transaction(() async {
    final events = <SystemEvent>[];
    final today = world.today.iso;
    // Не из world: срез мог устареть, пока шла обработка предыдущего.
    final settings = await _settings.read();

    final yesterday = world.game.days[world.today.previous];
    if (yesterday != null && yesterday.day.iso != settings.warnedOn) {
      final ignored = !(yesterday.penalty?.isDone ?? true);
      if (yesterday.isFailed || ignored) {
        await _settings.update((s) => s.copyWith(warnedOn: yesterday.day.iso));
        events.add(
          DayFailedEvent(
            lostXp: yesterday.penaltyXp,
            penaltyIgnored: ignored,
            misses: yesterday.misses,
          ),
        );
      }
    }

    for (final boss in world.bosses) {
      final progress = BossProgress.of(boss, world);
      if (progress.status != BossStatus.active || !progress.isReached) continue;
      final updated =
          await (_db.update(_db.bosses)
                ..where((t) => t.id.equals(boss.id) & t.defeatedOn.isNull()))
              .write(BossesCompanion(defeatedOn: Value(today)));
      if (updated == 0) continue;
      events.add(BossDefeatedEvent(boss.title, boss.rewardXp));
      if (boss.rewardTitle.isNotEmpty) {
        await _unlock(
          events,
          id: 'boss:${boss.id}',
          name: boss.rewardTitle,
          description: 'Босс «${boss.title}» повержен',
          today: today,
        );
      }
    }

    final owned = {for (final title in world.titles) title.id};
    for (final title in titleCatalog) {
      if (owned.contains(title.id) || !title.isEarned(world.lifetime)) continue;
      await _unlock(
        events,
        id: title.id,
        name: title.name,
        description: title.description,
        today: today,
      );
    }

    final level = world.game.level;
    final before = settings.celebratedLevel;
    if (level > before) {
      await _settings.update((s) => s.copyWith(celebratedLevel: level));
      final rank = Rank.forLevel(level);
      events.add(
        rank == Rank.forLevel(before) ? LevelUpEvent(level) : RankUpEvent(rank),
      );
    }
    return events;
  });

  Future<void> _unlock(
    List<SystemEvent> events, {
    required String id,
    required String name,
    required String description,
    required String today,
  }) async {
    final row = await _db
        .into(_db.titles)
        .insertReturningOrNull(
          TitlesCompanion.insert(
            id: id,
            name: name,
            description: description,
            unlockedOn: today,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (row != null) events.add(TitleEvent(name, description));
  }
}
