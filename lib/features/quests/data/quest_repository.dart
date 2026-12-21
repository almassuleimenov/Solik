import 'package:drift/drift.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/codeforces/domain/codeforces_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

enum EntrySource {
  manual('вручную'),
  codeforces('Codeforces'),
  health('Health');

  const EntrySource(this.label);

  final String label;

  static EntrySource byName(String name) =>
      values.asNameMap()[name] ?? EntrySource.manual;
}

/// Недельный лимит дней отдыха исчерпан.
class RestLimitException implements Exception {
  const RestLimitException(this.limit);
  final int limit;
}

/// Эта задача уже засчитана.
class DuplicateEntryException implements Exception {
  const DuplicateEntryException();
}

/// Запись всего, что пользователь сделал за день.
class QuestRepository {
  QuestRepository(this._db, this._now);

  final AppDatabase _db;
  final DateTime Function() _now;

  Future<void> addEntry({
    required Day day,
    required String itemId,
    required QuestCategory category,
    required double amount,
    String? activity,
    int? subjectId,
    int? projectId,
  }) => _db
      .into(_db.entries)
      .insert(
        EntriesCompanion.insert(
          date: day.iso,
          itemId: itemId,
          categoryId: category.id,
          amount: amount,
          createdAt: _now(),
          activity: Value(activity),
          subjectId: Value(subjectId),
          projectId: Value(projectId),
        ),
      );

  /// Ручная запись задачи. Ссылка на Codeforces превращается в тот же ключ,
  /// что использует синхронизация, поэтому задача не посчитается дважды.
  Future<void> addProblem({
    required Day day,
    required String platform,
    String title = '',
    String url = '',
    int? rating,
    String topic = '',
  }) async {
    final externalId = codeforcesKeyFromUrl(url);
    final inserted = await _db
        .into(_db.entries)
        .insertReturningOrNull(
          EntriesCompanion.insert(
            date: day.iso,
            itemId: ItemIds.solved,
            categoryId: QuestCategory.agility.id,
            amount: 1,
            createdAt: _now(),
            externalId: Value(externalId),
            platform: Value(platform),
            title: Value(_nullIfBlank(title)),
            url: Value(_nullIfBlank(url)),
            rating: Value(rating),
            topic: Value(_nullIfBlank(topic)),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (inserted == null) throw const DuplicateEntryException();
  }

  Future<void> deleteEntry(int id) =>
      (_db.delete(_db.entries)..where((t) => t.id.equals(id))).go();

  Future<void> restoreEntry(EntryRow entry) =>
      _db.into(_db.entries).insert(entry, mode: InsertMode.insertOrIgnore);

  Future<void> setNote(Day day, String note) => _db
      .into(_db.days)
      .insert(
        DaysCompanion.insert(date: day.iso, note: Value(note)),
        onConflict: DoUpdate((_) => DaysCompanion(note: Value(note))),
      );

  /// Отмечает день отдыхом. Лимит действует на ISO-неделю.
  Future<void> setRest(Day day, {required bool rest, required int limit}) =>
      _db.transaction(() async {
        if (rest) {
          final week = IsoWeek.of(day);
          final taken =
              await (_db.select(_db.days)..where(
                    (t) =>
                        t.isRest &
                        t.date.isBetweenValues(
                          week.monday.iso,
                          week.sunday.iso,
                        ) &
                        t.date.equals(day.iso).not(),
                  ))
                  .get();
          if (taken.length >= limit) throw RestLimitException(limit);
        }
        await _db
            .into(_db.days)
            .insert(
              DaysCompanion.insert(date: day.iso, isRest: Value(rest)),
              onConflict: DoUpdate((_) => DaysCompanion(isRest: Value(rest))),
            );
      });

  /// Сон относится к дню пробуждения: так квест можно закрыть, пока день идёт.
  Future<void> logSleep({
    required DateTime bedAt,
    required DateTime wakeAt,
    EntrySource source = EntrySource.manual,
  }) {
    if (!wakeAt.isAfter(bedAt)) {
      throw ArgumentError.value(wakeAt, 'wakeAt', 'Подъём раньше отбоя');
    }
    return _db
        .into(_db.sleepLogs)
        .insertOnConflictUpdate(
          SleepLogsCompanion.insert(
            date: Day.fromDateTime(wakeAt).iso,
            bedAt: bedAt,
            wakeAt: wakeAt,
            source: Value(source.name),
          ),
        );
  }

  Future<void> deleteSleep(Day day) =>
      (_db.delete(_db.sleepLogs)..where((t) => t.date.equals(day.iso))).go();

  Future<void> addIncome({
    required Day day,
    required double amount,
    required String currency,
    required double rateToKzt,
    String client = '',
    String note = '',
  }) => _db
      .into(_db.incomes)
      .insert(
        IncomesCompanion.insert(
          date: day.iso,
          amountMinor: (amount * 100).round(),
          currency: currency,
          rateToKzt: rateToKzt,
          client: Value(client.trim()),
          note: Value(note.trim()),
        ),
      );

  Future<void> deleteIncome(int id) =>
      (_db.delete(_db.incomes)..where((t) => t.id.equals(id))).go();

  Future<void> restoreIncome(IncomeRow income) =>
      _db.into(_db.incomes).insert(income, mode: InsertMode.insertOrIgnore);

  static String? _nullIfBlank(String value) =>
      value.trim().isEmpty ? null : value.trim();
}
