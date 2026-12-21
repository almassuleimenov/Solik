import 'dart:io';

import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sistema/core/database/app_database.dart';

import 'generated_migrations/schema.dart';

/// Работает для любой версии схемы без правок: достаточно выгрузить новый
/// дамп в drift_schemas и перегенерировать generated_migrations.
void main() {
  late SchemaVerifier verifier;
  const current = AppDatabase.currentSchemaVersion;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('для каждой версии схемы есть дамп', () {
    for (var version = 1; version <= current; version++) {
      expect(
        File('drift_schemas/drift_schema_v$version.json').existsSync(),
        isTrue,
        reason: 'Нет дампа v$version: см. README, «Как добавить миграцию»',
      );
    }
    expect(GeneratedHelper.versions, [for (var v = 1; v <= current; v++) v]);
  });

  test('таблицы в коде совпадают с дампом текущей версии', () async {
    // Падает, если таблицу изменили, а schemaVersion не подняли.
    final connection = await verifier.startAt(current);
    final db = AppDatabase(connection);
    await verifier.migrateAndValidate(db, current);
    await db.close();
  });

  for (var from = 1; from <= current; from++) {
    test('данные v$from переживают переход на v$current', () async {
      final schema = await verifier.schemaAt(from);
      // Столбцы первой версии есть во всех следующих: их нельзя удалять.
      schema.rawDatabase
        ..execute(
          "INSERT INTO categories (id, enabled, xp_weight, any_item, sort) "
          "VALUES ('str', 1, 1.5, 0, 0)",
        )
        ..execute(
          "INSERT INTO quest_items "
          "(id, category_id, name, unit, target, sort) "
          "VALUES ('pushups', 'str', 'Отжимания', 'раз', 42, 0)",
        )
        ..execute("INSERT INTO days (date, note) VALUES ('2026-03-02', 'да')")
        ..execute(
          "INSERT INTO day_norms (date, item_id, category_id, name, unit, "
          "target, xp_weight, any_item, sort) VALUES "
          "('2026-03-02', 'pushups', 'str', 'Отжимания', 'раз', 42, 1.5, 0, 0)",
        )
        ..execute(
          "INSERT INTO entries (date, item_id, category_id, amount, "
          "created_at) VALUES ('2026-03-02', 'pushups', 'str', 50, "
          "'2026-03-02T12:00:00.000')",
        )
        ..execute(
          "INSERT INTO incomes (date, amount_minor, currency, rate_to_kzt) "
          "VALUES ('2026-03-02', 100050, 'KZT', 1)",
        )
        ..execute(
          "INSERT INTO sleep_logs (date, bed_at, wake_at) VALUES "
          "('2026-03-02', '2026-03-02T00:10:00.000', "
          "'2026-03-02T07:30:00.000')",
        );

      final db = AppDatabase(schema.newConnection());
      await verifier.migrateAndValidate(db, current);

      expect((await db.select(db.questItems).getSingle()).target, 42);
      expect((await db.select(db.days).getSingle()).note, 'да');
      expect((await db.select(db.dayNorms).getSingle()).xpWeight, 1.5);
      expect((await db.select(db.entries).getSingle()).amount, 50);
      expect((await db.select(db.incomes).getSingle()).amountMinor, 100050);
      final sleep = await db.select(db.sleepLogs).getSingle();
      expect((sleep.bedAt.hour, sleep.bedAt.minute), (0, 10));
      await db.close();
      schema.close();
    });
  }
}
