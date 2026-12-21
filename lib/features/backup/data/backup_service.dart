import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/features/backup/data/backup_codec.dart';

enum BackupKind {
  weekly('weekly', 'Еженедельная', 4),
  beforeImport('before-import', 'Перед импортом', 3),
  beforeReset('before-reset', 'Перед сбросом', 3),
  beforeMigration('before-migration', 'Перед обновлением базы', 3);

  const BackupKind(this.prefix, this.label, this.keep);

  final String prefix;
  final String label;

  /// Сколько последних копий этого вида хранить.
  final int keep;
}

class BackupFile {
  const BackupFile(this.file, this.kind, this.modified);

  final File file;
  final BackupKind kind;
  final DateTime modified;
}

/// Экспорт, импорт и автоматические копии.
class BackupService {
  BackupService(this._db, this._directory, this._now);

  final AppDatabase _db;
  final Directory _directory;
  final DateTime Function() _now;

  Future<BackupDocument> snapshot() => _db.transaction(() async {
    final tables = <String, List<Map<String, Object?>>>{};
    for (final table in _db.allTables) {
      final rows = await _db
          .customSelect('SELECT * FROM "${table.actualTableName}"')
          .get();
      tables[table.actualTableName] = [for (final row in rows) row.data];
    }
    return BackupDocument(
      schemaVersion: _db.schemaVersion,
      exportedAt: _now(),
      tables: tables,
    );
  });

  /// Пишет копию в [directory] под именем для кнопки «Поделиться».
  Future<File> exportTo(Directory directory) async {
    final name = 'sistema-backup-${_stamp(_now())}.json';
    return _write(File(p.join(directory.path, name)));
  }

  Future<File> createLocal(BackupKind kind) async {
    await _directory.create(recursive: true);
    final name = '${kind.prefix}-${_stamp(_now())}.json';
    final file = await _write(File(p.join(_directory.path, name)));
    await pruneBackups(_directory, kind);
    return file;
  }

  Future<List<BackupFile>> listLocal() async {
    if (!await _directory.exists()) return const [];
    final result = <BackupFile>[];
    await for (final entity in _directory.list()) {
      if (entity is! File || p.extension(entity.path) != '.json') continue;
      final name = p.basename(entity.path);
      for (final kind in BackupKind.values) {
        if (name.startsWith('${kind.prefix}-')) {
          result.add(BackupFile(entity, kind, await entity.lastModified()));
        }
      }
    }
    return result..sort((a, b) => b.modified.compareTo(a.modified));
  }

  BackupDocument parse(String source) =>
      BackupDocument.decode(source, currentSchema: _db.schemaVersion);

  /// Заменяет все данные содержимым копии. Перед заменой сохраняет текущие
  /// данные. Любая ошибка откатывает транзакцию целиком.
  Future<void> restore(BackupDocument document) async {
    final rows = _validate(document);
    await createLocal(BackupKind.beforeImport);
    await _db.transaction(() async {
      // Проверку ссылок откладываем до конца: порядок таблиц тогда не важен.
      await _db.customStatement('PRAGMA defer_foreign_keys = ON');
      for (final table in _db.allTables.toList().reversed) {
        await _db.customStatement('DELETE FROM "${table.actualTableName}"');
      }
      for (final MapEntry(key: table, value: list) in rows.entries) {
        for (final row in list) {
          final columns = row.keys.map((c) => '"$c"').join(', ');
          final marks = List.filled(row.length, '?').join(', ');
          await _db.customStatement(
            'INSERT INTO "$table" ($columns) VALUES ($marks)',
            row.values.toList(),
          );
        }
      }
      final broken = await _db.customSelect('PRAGMA foreign_key_check').get();
      if (broken.isNotEmpty) {
        throw const BackupException('Копия повреждена: связи между таблицами.');
      }
    });
    _db.markTablesUpdated(_db.allTables);
  }

  /// Сверяет строки с текущей схемой. Лишние столбцы и таблицы старых версий
  /// пропускаются, недостающие получат значения по умолчанию.
  Map<String, List<Map<String, Object?>>> _validate(BackupDocument document) {
    final result = <String, List<Map<String, Object?>>>{};
    for (final table in _db.allTables) {
      final name = table.actualTableName;
      final source = document.tables[name];
      if (source == null) {
        if (document.schemaVersion == _db.schemaVersion) {
          throw BackupException('Копия повреждена: нет таблицы «$name».');
        }
        continue;
      }
      result[name] = [for (final row in source) _validateRow(name, table, row)];
    }
    if (result['categories']?.isEmpty ?? true) {
      throw const BackupException('Копия пуста: в ней нет категорий.');
    }
    return result;
  }

  Map<String, Object?> _validateRow(
    String name,
    TableInfo<Table, dynamic> table,
    Map<String, Object?> row,
  ) {
    final result = <String, Object?>{};
    for (final column in table.$columns) {
      final key = column.$name;
      if (!row.containsKey(key)) continue;
      final value = row[key];
      final valid = switch (value) {
        null => column.$nullable,
        _ => switch (column.driftSqlType) {
          DriftSqlType.int || DriftSqlType.bool => value is int,
          DriftSqlType.double => value is num,
          _ => value is String,
        },
      };
      if (!valid) {
        throw BackupException('Копия повреждена: «$name.$key».');
      }
      result[key] = value;
    }
    if (result.isEmpty) throw BackupException('Копия повреждена: «$name».');
    return result;
  }

  Future<File> _write(File file) async {
    // Сначала во временный файл: обрыв записи не испортит готовую копию.
    final temp = File('${file.path}.tmp');
    await temp.writeAsString((await snapshot()).encode(), flush: true);
    return temp.rename(file.path);
  }
}

/// Удаляет самые старые копии вида [kind] сверх лимита.
Future<void> pruneBackups(Directory directory, BackupKind kind) async {
  final files = [
    await for (final entity in directory.list())
      if (entity is File &&
          p.basename(entity.path).startsWith('${kind.prefix}-'))
        entity,
  ];
  // В имени стоит дата, поэтому сортировка по имени — это сортировка по дате.
  files.sort((a, b) => b.path.compareTo(a.path));
  for (final old in files.skip(kind.keep)) {
    await old.delete();
  }
}

String _stamp(DateTime time) =>
    time.toIso8601String().substring(0, 23).replaceAll(RegExp('[:.]'), '-');

String backupStamp(DateTime time) => _stamp(time);
