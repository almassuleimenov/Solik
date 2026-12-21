import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/features/bosses/data/boss_repository.dart';
import 'package:sistema/features/game/data/day_repository.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/game/data/world_repository.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

/// Приложение без интерфейса: база в памяти и управляемые часы.
class TestApp {
  TestApp({DateTime? now, AppDatabase? database})
    : now = now ?? DateTime(2026, 3, 2, 12),
      db = database ?? AppDatabase(NativeDatabase.memory()) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(db.close);
  }

  DateTime now;
  final AppDatabase db;

  late final days = DayRepository(db);
  late final settings = SettingsRepository(db, days);
  late final worlds = WorldRepository(db, days, settings, () => now);
  late final quests = QuestRepository(db, () => now);
  late final bosses = BossRepository(db);
  late final progress = ProgressService(db, settings);

  Future<World> load() => worlds.load();

  Future<void> add(String itemId, double amount, {Day? day}) async {
    final item = await (db.select(
      db.questItems,
    )..where((t) => t.id.equals(itemId))).getSingle();
    await quests.addEntry(
      day: day ?? (await load()).today,
      itemId: itemId,
      category: QuestCategory.byId(item.categoryId),
      amount: amount,
    );
  }

  /// Закрывает все квесты дня [day] ровно по норме.
  Future<void> completeDay(Day day) async {
    for (final norm in (await load()).norms[day]!) {
      if (norm.isBedtime) {
        await quests.logSleep(
          bedAt: day.previous.at(23 * 60),
          wakeAt: day.at(7 * 60),
        );
      } else {
        await add(norm.itemId, norm.target, day: day);
      }
    }
  }
}

Directory tempDir() {
  final dir = Directory.systemTemp.createTempSync('sistema_test');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

Value<T> val<T>(T value) => Value(value);
