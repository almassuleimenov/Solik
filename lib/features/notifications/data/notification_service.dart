import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/notifications/domain/notification_planner.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

abstract interface class NotificationService {
  Future<void> init();

  /// Спрашивает разрешение. false — пользователь отказал.
  Future<bool> requestPermission();

  /// Полностью заменяет расписание.
  Future<void> reschedule(List<PlannedNotification> plan);
  Future<void> showEvent(SystemEvent event);
}

/// Текст сообщения Системы: один и тот же в уведомлении и в окне.
(String, String) describeEvent(SystemEvent event) => switch (event) {
  LevelUpEvent(:final level) => (
    'Уровень повышен',
    'Игрок достиг уровня $level',
  ),
  RankUpEvent(:final rank) => (
    'Новый ранг: ${rank.label}',
    'Игрок признан охотником ранга ${rank.label}',
  ),
  TitleEvent(:final name, :final description) => (
    'Получен титул «$name»',
    description,
  ),
  BossDefeatedEvent(:final title, :final rewardXp) => (
    'Босс повержен',
    '«$title». Награда: $rewardXp XP',
  ),
  DayFailedEvent(:final lostXp, :final penaltyIgnored, :final misses) => (
    penaltyIgnored ? 'Штраф не выполнен' : 'Ежедневный квест провален',
    [
      if (lostXp > 0) 'Списано $lostXp XP.',
      if (misses >= 2)
        'Пропущено дней подряд: $misses. Главное правило нарушено, '
            'штраф будет расти.'
      else if (misses == 1)
        'Стрик сброшен. Не пропускай второй день подряд.',
      if (misses > 0) 'На сегодня назначен штрафной квест.',
    ].join(' '),
  ),
};

class LocalNotificationService implements NotificationService {
  LocalNotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Мгновенные сообщения живут в своём диапазоне id и не затирают план.
  static const _eventIdBase = 100000;

  final FlutterLocalNotificationsPlugin _plugin;
  List<PlannedNotification>? _current;
  var _eventId = _eventIdBase;

  static const _details = NotificationDetails(
    iOS: DarwinNotificationDetails(threadIdentifier: 'system'),
  );

  @override
  Future<void> init() async {
    tz_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        // Разрешение спрашиваем сами, с объяснением, а не при запуске.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
  }

  @override
  Future<bool> requestPermission() async =>
      await _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true) ??
      false;

  @override
  Future<void> reschedule(List<PlannedNotification> plan) async {
    // Расписание пересчитывается после каждой записи, а меняется редко.
    if (const ListEquality<PlannedNotification>().equals(plan, _current)) {
      return;
    }
    await _updateLocation();
    await _plugin.cancelAllPendingNotifications();
    for (final (id, item) in plan.indexed) {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(item.at, tz.local),
        title: item.title,
        body: item.body,
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexact,
      );
    }
    _current = plan;
  }

  @override
  Future<void> showEvent(SystemEvent event) async {
    final (title, body) = describeEvent(event);
    await _plugin.show(
      id: _eventId++,
      title: '[Система] $title',
      body: body,
      notificationDetails: _details,
    );
  }

  Future<void> _updateLocation() async {
    try {
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } on tz.LocationNotFoundException {
      // Момент времени всё равно верный: план построен из местных DateTime.
      tz.setLocalLocation(tz.UTC);
    } on PlatformException {
      tz.setLocalLocation(tz.UTC);
    }
  }
}
