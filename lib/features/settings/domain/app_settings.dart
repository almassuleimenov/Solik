/// Настройки приложения. Хранятся одним JSON в таблице `settings`, поэтому
/// новое поле не требует миграции: достаточно значения по умолчанию.
class AppSettings {
  const AppSettings({
    this.nickname = 'Игрок',
    this.avatarBase64,
    this.dayEndMinutes = 4 * 60,
    this.notificationsEnabled = true,
    this.morningMinutes = 8 * 60,
    this.eveningMinutes = 21 * 60,
    this.weeklyMinutes = 20 * 60,
    this.cfHandle = '',
    this.cfRating,
    this.cfSyncedAt,
    this.healthEnabled = false,
    this.currency = 'KZT',
    this.usdRate = 500,
    this.krwRate = 0.35,
    this.monthIncomeGoalKzt = 0,
    this.yearIncomeGoalKzt = 0,
    this.restDaysPerWeek = 1,
    this.pendingBedAt,
    this.celebratedLevel = 1,
    this.lastWeeklyBackup,
    this.warnedOn,
    this.welcomed = false,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    const d = AppSettings();
    DateTime? date(String key) => switch (json[key]) {
      final String value => DateTime.tryParse(value),
      _ => null,
    };
    T read<T>(String key, T fallback) => switch (json[key]) {
      final T value => value,
      _ => fallback,
    };
    double number(String key, double fallback) => switch (json[key]) {
      final num value => value.toDouble(),
      _ => fallback,
    };
    return AppSettings(
      nickname: read('nickname', d.nickname),
      avatarBase64: read<String?>('avatarBase64', null),
      dayEndMinutes: read('dayEndMinutes', d.dayEndMinutes),
      notificationsEnabled: read(
        'notificationsEnabled',
        d.notificationsEnabled,
      ),
      morningMinutes: read('morningMinutes', d.morningMinutes),
      eveningMinutes: read('eveningMinutes', d.eveningMinutes),
      weeklyMinutes: read('weeklyMinutes', d.weeklyMinutes),
      cfHandle: read('cfHandle', d.cfHandle),
      cfRating: read<int?>('cfRating', null),
      cfSyncedAt: date('cfSyncedAt'),
      healthEnabled: read('healthEnabled', d.healthEnabled),
      currency: read('currency', d.currency),
      usdRate: number('usdRate', d.usdRate),
      krwRate: number('krwRate', d.krwRate),
      monthIncomeGoalKzt: number('monthIncomeGoalKzt', 0),
      yearIncomeGoalKzt: number('yearIncomeGoalKzt', 0),
      restDaysPerWeek: read('restDaysPerWeek', d.restDaysPerWeek),
      pendingBedAt: date('pendingBedAt'),
      celebratedLevel: read('celebratedLevel', d.celebratedLevel),
      lastWeeklyBackup: date('lastWeeklyBackup'),
      warnedOn: read<String?>('warnedOn', null),
      welcomed: read('welcomed', d.welcomed),
    );
  }

  static const currencies = ['KZT', 'USD', 'KRW'];

  final String nickname;
  final String? avatarBase64;

  /// Конец игрового дня, минуты от полуночи.
  final int dayEndMinutes;
  final bool notificationsEnabled;
  final int morningMinutes;
  final int eveningMinutes;
  final int weeklyMinutes;
  final String cfHandle;
  final int? cfRating;
  final DateTime? cfSyncedAt;
  final bool healthEnabled;
  final String currency;

  /// Курсы к KZT вводятся вручную: своего сервера у приложения нет.
  final double usdRate;
  final double krwRate;
  final double monthIncomeGoalKzt;
  final double yearIncomeGoalKzt;
  final int restDaysPerWeek;

  /// Время нажатия «Ложусь спать», пока не нажато «Проснулся».
  final DateTime? pendingBedAt;

  /// До какого уровня уже показаны поздравления.
  final int celebratedLevel;
  final DateTime? lastWeeklyBackup;

  /// Последний проваленный день, о котором Система уже предупредила.
  final String? warnedOn;

  /// Приветствие показано, разрешение на уведомления запрошено.
  final bool welcomed;

  double rateToKzt(String currency) => switch (currency) {
    'USD' => usdRate,
    'KRW' => krwRate,
    _ => 1,
  };

  Map<String, dynamic> toJson() => {
    'nickname': nickname,
    'avatarBase64': avatarBase64,
    'dayEndMinutes': dayEndMinutes,
    'notificationsEnabled': notificationsEnabled,
    'morningMinutes': morningMinutes,
    'eveningMinutes': eveningMinutes,
    'weeklyMinutes': weeklyMinutes,
    'cfHandle': cfHandle,
    'cfRating': cfRating,
    'cfSyncedAt': cfSyncedAt?.toIso8601String(),
    'healthEnabled': healthEnabled,
    'currency': currency,
    'usdRate': usdRate,
    'krwRate': krwRate,
    'monthIncomeGoalKzt': monthIncomeGoalKzt,
    'yearIncomeGoalKzt': yearIncomeGoalKzt,
    'restDaysPerWeek': restDaysPerWeek,
    'pendingBedAt': pendingBedAt?.toIso8601String(),
    'celebratedLevel': celebratedLevel,
    'lastWeeklyBackup': lastWeeklyBackup?.toIso8601String(),
    'warnedOn': warnedOn,
    'welcomed': welcomed,
  };

  /// Для полей, которые можно очистить, передаётся функция: `() => null`.
  AppSettings copyWith({
    String? nickname,
    String? Function()? avatarBase64,
    int? dayEndMinutes,
    bool? notificationsEnabled,
    int? morningMinutes,
    int? eveningMinutes,
    int? weeklyMinutes,
    String? cfHandle,
    int? Function()? cfRating,
    DateTime? Function()? cfSyncedAt,
    bool? healthEnabled,
    String? currency,
    double? usdRate,
    double? krwRate,
    double? monthIncomeGoalKzt,
    double? yearIncomeGoalKzt,
    int? restDaysPerWeek,
    DateTime? Function()? pendingBedAt,
    int? celebratedLevel,
    DateTime? Function()? lastWeeklyBackup,
    String? warnedOn,
    bool? welcomed,
  }) => AppSettings(
    nickname: nickname ?? this.nickname,
    avatarBase64: avatarBase64 == null ? this.avatarBase64 : avatarBase64(),
    dayEndMinutes: dayEndMinutes ?? this.dayEndMinutes,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    morningMinutes: morningMinutes ?? this.morningMinutes,
    eveningMinutes: eveningMinutes ?? this.eveningMinutes,
    weeklyMinutes: weeklyMinutes ?? this.weeklyMinutes,
    cfHandle: cfHandle ?? this.cfHandle,
    cfRating: cfRating == null ? this.cfRating : cfRating(),
    cfSyncedAt: cfSyncedAt == null ? this.cfSyncedAt : cfSyncedAt(),
    healthEnabled: healthEnabled ?? this.healthEnabled,
    currency: currency ?? this.currency,
    usdRate: usdRate ?? this.usdRate,
    krwRate: krwRate ?? this.krwRate,
    monthIncomeGoalKzt: monthIncomeGoalKzt ?? this.monthIncomeGoalKzt,
    yearIncomeGoalKzt: yearIncomeGoalKzt ?? this.yearIncomeGoalKzt,
    restDaysPerWeek: restDaysPerWeek ?? this.restDaysPerWeek,
    pendingBedAt: pendingBedAt == null ? this.pendingBedAt : pendingBedAt(),
    celebratedLevel: celebratedLevel ?? this.celebratedLevel,
    lastWeeklyBackup: lastWeeklyBackup == null
        ? this.lastWeeklyBackup
        : lastWeeklyBackup(),
    warnedOn: warnedOn ?? this.warnedOn,
    welcomed: welcomed ?? this.welcomed,
  );
}
