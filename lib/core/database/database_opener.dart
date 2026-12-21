import 'dart:io';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/features/backup/data/backup_codec.dart';
import 'package:sistema/features/backup/data/backup_service.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

const databaseFileName = 'sistema.sqlite';

Directory backupDirectory(Directory support) =>
    Directory(p.join(support.path, 'backups'));

/// Открывает базу из [support] (Application Support). Эта папка переживает
/// установку новой версии поверх старой.
Future<AppDatabase> openAppDatabase(Directory support) async {
  await support.create(recursive: true);
  final file = File(p.join(support.path, databaseFileName));
  await backupBeforeMigration(
    file: file,
    directory: backupDirectory(support),
    targetVersion: AppDatabase.currentSchemaVersion,
    now: DateTime.now(),
  );
  return AppDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (db) => db.execute('PRAGMA journal_mode = WAL'),
    ),
  );
}

/// Если схема файла старее [targetVersion], сохраняет данные ДО миграции.
///
/// Работает напрямую через sqlite3, без классов Drift: они описывают уже
/// новую схему и старый файл прочитать не могут. Если копию сделать не
/// удалось, исключение не даёт миграции начаться.
Future<File?> backupBeforeMigration({
  required File file,
  required Directory directory,
  required int targetVersion,
  required DateTime now,
}) async {
  if (!await file.exists()) return null;
  final db = sqlite.sqlite3.open(file.path);
  try {
    final version = db.userVersion;
    if (version == 0 || version >= targetVersion) return null;
    await directory.create(recursive: true);

    final tables = db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name NOT LIKE 'sqlite_%'",
    );
    final document = BackupDocument(
      schemaVersion: version,
      exportedAt: now,
      tables: {
        for (final table in tables)
          table['name'] as String: [
            for (final row in db.select('SELECT * FROM "${table['name']}"'))
              Map<String, Object?>.of(row),
          ],
      },
    );
    final base =
        '${BackupKind.beforeMigration.prefix}-${backupStamp(now)}-v$version';
    final json = File(p.join(directory.path, '$base.json'));
    await json.writeAsString(document.encode(), flush: true);
    await pruneBackups(directory, BackupKind.beforeMigration);
    return json;
  } finally {
    db.close();
  }
}
