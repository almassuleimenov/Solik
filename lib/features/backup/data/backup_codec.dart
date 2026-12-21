import 'dart:convert';

/// Файл резервной копии: сырые строки таблиц плюс версия схемы и дата.
class BackupDocument {
  const BackupDocument({
    required this.schemaVersion,
    required this.exportedAt,
    required this.tables,
  });

  static const format = 'sistema-backup';
  static const formatVersion = 1;

  final int schemaVersion;
  final DateTime exportedAt;
  final Map<String, List<Map<String, Object?>>> tables;

  int get rowCount => tables.values.fold(0, (sum, rows) => sum + rows.length);

  String encode() => jsonEncode({
    'format': format,
    'formatVersion': formatVersion,
    'schemaVersion': schemaVersion,
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'tables': tables,
  });

  /// Разбирает файл и проверяет его каркас. Содержимое строк проверяет
  /// импорт: только он знает столбцы текущей схемы.
  static BackupDocument decode(String source, {required int currentSchema}) {
    final Object? json;
    try {
      json = jsonDecode(source);
    } on FormatException {
      throw const BackupException('Это не JSON: файл повреждён или не тот.');
    }
    if (json is! Map<String, dynamic> || json['format'] != format) {
      throw const BackupException('Это не резервная копия «Системы».');
    }
    final fileVersion = json['formatVersion'];
    final schema = json['schemaVersion'];
    final exportedAt = DateTime.tryParse('${json['exportedAt']}');
    final tables = json['tables'];
    if (fileVersion is! int ||
        schema is! int ||
        schema < 1 ||
        exportedAt == null ||
        tables is! Map<String, dynamic>) {
      throw const BackupException('Копия повреждена: нет обязательных полей.');
    }
    if (fileVersion > formatVersion || schema > currentSchema) {
      throw const BackupException(
        'Копия сделана более новой версией приложения. Сначала обнови его.',
      );
    }
    return BackupDocument(
      schemaVersion: schema,
      exportedAt: exportedAt,
      tables: {
        for (final MapEntry(:key, :value) in tables.entries)
          key: _rows(key, value),
      },
    );
  }

  static List<Map<String, Object?>> _rows(String table, Object? value) {
    if (value is! List || value.any((row) => row is! Map<String, dynamic>)) {
      throw BackupException('Копия повреждена: таблица «$table».');
    }
    return value.cast<Map<String, dynamic>>();
  }
}

class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}
