import 'package:drift/drift.dart';

/// Показания часов без пояса. Отбой в 00:30 остаётся отбоем в 00:30, даже
/// если потом открыть историю в другом часовом поясе.
class WallClockConverter extends TypeConverter<DateTime, String> {
  const WallClockConverter();

  @override
  DateTime fromSql(String fromDb) => DateTime.parse(fromDb);

  @override
  String toSql(DateTime value) => DateTime(
    value.year,
    value.month,
    value.day,
    value.hour,
    value.minute,
  ).toIso8601String();
}

// Схема v1. После первого релиза существующие столбцы не менять: только
// новая schemaVersion и шаг миграции (см. README, «Как добавить миграцию»).

/// Настройки: ключ и значение в JSON. Новая настройка не требует миграции.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('CategoryRow')
class Categories extends Table {
  TextColumn get id => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  RealColumn get xpWeight => real().withDefault(const Constant(1))();

  /// true: достаточно выполнить любой пункт; false: нужны все.
  BoolColumn get anyItem => boolean().withDefault(const Constant(false))();
  IntColumn get sort => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Пункт квеста с дневной нормой: отжимания, задачи CP, минуты корейского.
@DataClassName('QuestItemRow')
class QuestItems extends Table {
  TextColumn get id => text()();
  TextColumn get categoryId => text().references(Categories, #id)();
  TextColumn get name => text()();
  TextColumn get unit => text()();
  RealColumn get target => real()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  IntColumn get sort => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('DayRow')
class Days extends Table {
  TextColumn get date => text()();
  BoolColumn get isRest => boolean().withDefault(const Constant(false))();
  TextColumn get note => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {date};
}

/// Снимок норм, которые действовали в этот день. Настройки меняют только
/// текущий и будущие дни.
@DataClassName('DayNormRow')
class DayNorms extends Table {
  TextColumn get date =>
      text().references(Days, #date, onDelete: KeyAction.cascade)();
  TextColumn get itemId => text()();
  TextColumn get categoryId => text()();
  TextColumn get name => text()();
  TextColumn get unit => text()();
  RealColumn get target => real()();
  RealColumn get xpWeight => real()();
  BoolColumn get anyItem => boolean()();
  IntColumn get sort => integer()();

  @override
  Set<Column> get primaryKey => {date, itemId};
}

@DataClassName('SubjectRow')
class Subjects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

@DataClassName('ProjectRow')
class Projects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// Всё, что сделано: одна строка на одну запись пользователя или интеграции.
@DataClassName('EntryRow')
@TableIndex(name: 'entries_date', columns: {#date})
class Entries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get date => text()();
  TextColumn get itemId => text()();
  TextColumn get categoryId => text()();
  RealColumn get amount => real()();

  /// manual / codeforces / health.
  TextColumn get source => text().withDefault(const Constant('manual'))();

  /// Ключ против дублей: одна задача или тренировка засчитывается один раз.
  TextColumn get externalId => text().nullable().unique()();
  DateTimeColumn get createdAt => dateTime()();

  // Competitive programming.
  TextColumn get platform => text().nullable()();
  TextColumn get title => text().nullable()();
  TextColumn get url => text().nullable()();
  IntColumn get rating => integer().nullable()();
  TextColumn get topic => text().nullable()();

  // Языки, учёба, проекты.
  TextColumn get activity => text().nullable()();
  IntColumn get subjectId => integer().nullable().references(
    Subjects,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get projectId => integer().nullable().references(
    Projects,
    #id,
    onDelete: KeyAction.setNull,
  )();
}

/// Доход. Сумма в сотых долях валюты, чтобы не копить ошибки округления.
@DataClassName('IncomeRow')
@TableIndex(name: 'incomes_date', columns: {#date})
class Incomes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get date => text()();
  IntColumn get amountMinor => integer()();
  TextColumn get currency => text()();

  /// Курс к KZT на момент записи: старые суммы не плывут вместе с курсом.
  RealColumn get rateToKzt => real()();
  TextColumn get client => text().withDefault(const Constant(''))();
  TextColumn get note => text().withDefault(const Constant(''))();
}

/// Сон ночи, которая закончилась утром [date].
@DataClassName('SleepRow')
class SleepLogs extends Table {
  TextColumn get date => text()();
  TextColumn get bedAt => text().map(const WallClockConverter())();
  TextColumn get wakeAt => text().map(const WallClockConverter())();
  TextColumn get source => text().withDefault(const Constant('manual'))();

  @override
  Set<Column> get primaryKey => {date};
}

@DataClassName('BossRow')
class Bosses extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();

  /// manual, cf_rating, income, solved, level или другой BossMetric.id.
  TextColumn get metric => text()();
  TextColumn get unit => text().withDefault(const Constant(''))();
  RealColumn get startValue => real().withDefault(const Constant(0))();
  RealColumn get targetValue => real()();
  RealColumn get manualValue => real().withDefault(const Constant(0))();

  /// month / quarter / year.
  TextColumn get period => text()();
  TextColumn get startDate => text()();
  TextColumn get deadline => text()();
  IntColumn get rewardXp => integer()();
  TextColumn get rewardTitle => text().withDefault(const Constant(''))();

  /// День победы. Награда попадает в XP именно этого дня.
  TextColumn get defeatedOn => text().nullable()();
}

@DataClassName('TitleRow')
class Titles extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text()();
  TextColumn get unlockedOn => text()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Рефлексия недели (`2026-W52`) или месяца (`2026-12`).
@DataClassName('ReflectionRow')
class Reflections extends Table {
  TextColumn get period => text()();
  TextColumn get wentWell => text().withDefault(const Constant(''))();
  TextColumn get wentWrong => text().withDefault(const Constant(''))();
  TextColumn get change => text().withDefault(const Constant(''))();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {period};
}
