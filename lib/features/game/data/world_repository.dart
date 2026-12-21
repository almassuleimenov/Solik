import 'dart:async';

import 'package:collection/collection.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/features/game/data/day_repository.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

/// Собирает [World] и следит, чтобы он всегда соответствовал базе и часам.
class WorldRepository {
  WorldRepository(this._db, this._days, this._settings, this._now);

  final AppDatabase _db;
  final DayRepository _days;
  final SettingsRepository _settings;
  final DateTime Function() _now;

  final _refresh = StreamController<void>.broadcast();

  /// Перечитать всё: приложение вернулось на экран или сменился день.
  void refresh() => _refresh.add(null);

  Future<World> load() async {
    final settings = await _settings.read();
    final today = GameClock(dayEndMinutes: settings.dayEndMinutes)
        .dayOf(_now());
    await _days.ensureDays(today);

    // Одна транзакция, чтобы срез не застал половину чужой записи.
    return _db.transaction(() async {
      final norms = await _db.select(_db.dayNorms).get();
      final days = await _db.select(_db.days).get();
      final sleeps = await _db.select(_db.sleepLogs).get();
      final reflections = await _db.select(_db.reflections).get();
      final categories = await _db.select(_db.categories).get();
      final items = await _db.select(_db.questItems).get();
      return World(
        today: today,
        settings: settings,
        categories: categories.sortedBy<num>((c) => c.sort),
        items: items.sortedBy<num>((i) => i.sort),
        days: {for (final row in days) Day.parse(row.date): row},
        norms: groupBy(
          norms.map((row) => (Day.parse(row.date), _toNorm(row))),
          (pair) => pair.$1,
        ).map((day, list) => MapEntry(day, [for (final p in list) p.$2])),
        entries: await _db.select(_db.entries).get(),
        incomes: await _db.select(_db.incomes).get(),
        sleeps: {for (final row in sleeps) Day.parse(row.date): row},
        subjects: await _db.select(_db.subjects).get(),
        projects: await _db.select(_db.projects).get(),
        bosses: await _db.select(_db.bosses).get(),
        titles: await _db.select(_db.titles).get(),
        reflections: {for (final row in reflections) row.period: row},
      );
    });
  }

  /// Новый срез после каждого изменения базы. Пока идёт загрузка, все
  /// накопившиеся изменения схлопываются в одну повторную.
  Stream<World> watch() {
    late final StreamController<World> controller;
    StreamSubscription<void>? updates;
    StreamSubscription<void>? manual;
    Timer? dayTimer;
    var loading = false;
    var dirty = false;

    Future<void> reload() async {
      if (loading) {
        dirty = true;
        return;
      }
      loading = true;
      try {
        do {
          dirty = false;
          final world = await load();
          if (controller.isClosed) return;
          controller.add(world);
          dayTimer?.cancel();
          // Секунда запаса, чтобы таймер не сработал раньше смены дня.
          dayTimer = Timer(
            world.clock.remaining(_now()) + const Duration(seconds: 1),
            reload,
          );
        } while (dirty);
      } on Object catch (error, stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      } finally {
        loading = false;
      }
    }

    controller = StreamController<World>(
      onListen: () {
        updates = _db.tableUpdates().listen((_) => reload());
        manual = _refresh.stream.listen((_) => reload());
        unawaited(reload());
      },
      onCancel: () async {
        dayTimer?.cancel();
        await updates?.cancel();
        await manual?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> dispose() => _refresh.close();

  static ItemNorm _toNorm(DayNormRow row) => ItemNorm(
    itemId: row.itemId,
    category: QuestCategory.byId(row.categoryId),
    name: row.name,
    unit: row.unit,
    target: row.target,
    xpWeight: row.xpWeight,
    anyItem: row.anyItem,
    sort: row.sort,
  );
}
