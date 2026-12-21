import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/database/database_opener.dart';
import 'package:sistema/features/backup/data/backup_codec.dart';
import 'package:sistema/features/backup/data/backup_service.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'support.dart';

void main() {
  group('Экспорт и импорт', () {
    late TestApp app;
    late BackupService backups;
    late Directory dir;

    setUp(() async {
      app = TestApp();
      dir = tempDir();
      backups = BackupService(app.db, dir, () => app.now);
      final today = (await app.load()).today;
      await app.completeDay(today);
      await app.quests.setNote(today, 'Заметка «с кавычками»\nи переносом');
      await app.settings.addProject('Проект');
      await app.settings.update((s) => s.copyWith(nickname: 'Охотник'));
      await app.quests.addIncome(
        day: today,
        amount: 1234.56,
        currency: 'USD',
        rateToKzt: 512.3,
      );
    });

    test('копия восстанавливается в пустой базе без потерь', () async {
      final source = (await backups.snapshot()).encode();
      final before = await app.load();

      final fresh = TestApp();
      final target = BackupService(fresh.db, tempDir(), () => fresh.now);
      await target.restore(target.parse(source));
      final after = await fresh.load();

      expect(after.game.totalXp, before.game.totalXp);
      expect(after.settings.nickname, 'Охотник');
      expect(after.days[after.today]!.note, contains('«с кавычками»'));
      expect(after.incomes.single.amountMinor, 123456);
      expect(
        (await target.snapshot()).tables,
        (await backups.snapshot()).tables,
      );
    });

    test('перед импортом сохраняются текущие данные', () async {
      final document = await backups.snapshot();
      await app.add('pushups', 5);
      await backups.restore(document);
      final saved = (await backups.listLocal()).single;
      expect(saved.kind, BackupKind.beforeImport);
      final content = backups.parse(await saved.file.readAsString());
      expect(
        content.tables['entries']!.length,
        document.tables['entries']!.length + 1,
      );
    });

    test('повреждённая копия не меняет данные', () async {
      final before = (await backups.snapshot()).tables;
      Map<String, dynamic> json() =>
          jsonDecode(jsonEncode({'tables': before})) as Map<String, dynamic>;
      BackupDocument document(void Function(Map<String, dynamic>) damage) {
        final tables = json()['tables'] as Map<String, dynamic>;
        damage(tables);
        return BackupDocument.decode(
          jsonEncode({
            'format': BackupDocument.format,
            'formatVersion': 1,
            'schemaVersion': 1,
            'exportedAt': '2026-01-01T00:00:00Z',
            'tables': tables,
          }),
          currentSchema: 1,
        );
      }

      final damages = <void Function(Map<String, dynamic>)>[
        (t) => t.remove('entries'),
        (t) => (t['entries'] as List).first['amount'] = 'много',
        (t) => (t['entries'] as List).first['date'] = null,
        (t) => (t['quest_items'] as List).first['category_id'] = 'нет такой',
        (t) => t['categories'] = <Object>[],
      ];
      for (final damage in damages) {
        await expectLater(backups.restore(document(damage)), throwsA(anything));
        expect((await backups.snapshot()).tables, before);
      }
    });

    test('чужие и более новые файлы отвергаются', () {
      for (final source in [
        'не json',
        '[]',
        '{"format":"other"}',
        '{"format":"sistema-backup"}',
        jsonEncode({
          'format': 'sistema-backup',
          'formatVersion': 1,
          'schemaVersion': 999,
          'exportedAt': '2026-01-01T00:00:00Z',
          'tables': <String, Object>{},
        }),
      ]) {
        expect(() => backups.parse(source), throwsA(isA<BackupException>()));
      }
    });

    test('хранятся последние 4 еженедельные копии', () async {
      for (var week = 0; week < 6; week++) {
        app.now = DateTime(2026, 3, 2 + week * 7, 12);
        await backups.createLocal(BackupKind.weekly);
      }
      final files = await backups.listLocal();
      expect(files, hasLength(4));
      expect(
        files.map((f) => p.basename(f.file.path)),
        isNot(contains(startsWith('weekly-2026-03-02'))),
      );
    });
  });

  group('Копия перед миграцией', () {
    test('старая схема сохраняется до обновления', () async {
      final dir = tempDir();
      final file = File(p.join(dir.path, databaseFileName));
      sqlite.sqlite3.open(file.path)
        ..execute('CREATE TABLE days (date TEXT)')
        ..execute("INSERT INTO days VALUES ('2026-03-02')")
        ..userVersion = 1
        ..close();
      final backup = await backupBeforeMigration(
        file: file,
        directory: backupDirectory(dir),
        targetVersion: 2,
        now: DateTime(2026, 4),
      );
      final document = BackupDocument.decode(
        await backup!.readAsString(),
        currentSchema: 2,
      );
      expect(document.schemaVersion, 1);
      expect(document.tables['days'], [
        {'date': '2026-03-02'},
      ]);
    });

    test('при актуальной схеме копия не нужна', () async {
      final dir = tempDir();
      final db = await openAppDatabase(dir);
      await db.customSelect('SELECT 1').get();
      await db.close();
      final again = await openAppDatabase(dir);
      await again.customSelect('SELECT 1').get();
      await again.close();
      expect(backupDirectory(dir).existsSync(), isFalse);
    });

    test('данные переживают закрытие и повторное открытие', () async {
      final dir = tempDir();
      final db = await openAppDatabase(dir);
      await db.into(db.days).insert(DaysCompanion.insert(date: '2026-03-02'));
      await db.close();
      final again = await openAppDatabase(dir);
      expect(await again.select(again.days).get(), hasLength(1));
      await again.close();
    });

    test('база новее приложения не открывается и не портится', () async {
      final file = File(p.join(tempDir().path, 'db.sqlite'));
      sqlite.sqlite3.open(file.path)
        ..execute('CREATE TABLE future (x)')
        ..userVersion = 99
        ..close();
      final db = AppDatabase(NativeDatabase(file));
      await expectLater(
        db.customSelect('SELECT 1').get(),
        throwsA(isA<DatabaseTooNewException>()),
      );
      await db.close();
      final raw = sqlite.sqlite3.open(file.path);
      expect(raw.userVersion, 99);
      expect(raw.select('SELECT * FROM future'), isEmpty);
      raw.close();
    });
  });
}
