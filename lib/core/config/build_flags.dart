/// Флаги сборки. Задаются через `--dart-define`, по умолчанию выключены.
abstract final class BuildFlags {
  static const widget = bool.fromEnvironment('ENABLE_WIDGET');
  static const health = bool.fromEnvironment('ENABLE_HEALTH');
}

/// Идентификаторы приложения. Менять их НЕЛЬЗЯ: для iOS другой bundle id —
/// это другое приложение с пустой базой.
abstract final class AppIds {
  static const bundleId = 'com.almas.system';
  static const appGroup = 'group.com.almas.system';
}
