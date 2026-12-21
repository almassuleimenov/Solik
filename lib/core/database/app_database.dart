import 'package:drift/drift.dart';
import 'package:sistema/core/database/default_catalog.dart';
import 'package:sistema/core/database/tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Settings,
    Categories,
    QuestItems,
    Days,
    DayNorms,
    Subjects,
    Projects,
    Entries,
    Incomes,
    SleepLogs,
    Bosses,
    Titles,
    Reflections,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Увеличивать при каждом изменении таблиц. Порядок действий — в README.
  static const currentSchemaVersion = 1;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await seedDefaultCatalog(this);
    },
    onUpgrade: (m, from, to) async {
      if (from > to) {
        throw DatabaseTooNewException(found: from, supported: to);
      }
      // Шаги миграций добавляются сюда по одному на версию. База никогда
      // не пересоздаётся: отсутствие шага — ошибка, а не повод удалить данные.
      for (var version = from + 1; version <= to; version++) {
        final step = _steps[version];
        if (step == null) {
          throw StateError('Нет миграции на версию $version');
        }
        await step(m, this);
      }
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );

  /// Ключ — версия, НА которую переводит шаг.
  static final Map<int, Future<void> Function(Migrator m, AppDatabase db)>
  _steps = {};
}

/// Файл базы создан более новой версией приложения.
class DatabaseTooNewException implements Exception {
  const DatabaseTooNewException({required this.found, required this.supported});

  final int found;
  final int supported;

  @override
  String toString() =>
      'База версии $found новее приложения (поддерживается до $supported). '
      'Установи свежую сборку: данные на месте.';
}
