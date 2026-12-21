import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/widgets/system_window.dart';
import 'package:sistema/features/backup/data/backup_service.dart';
import 'package:sistema/features/codeforces/data/codeforces_sync.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/notifications/data/notification_service.dart';
import 'package:sistema/features/notifications/domain/notification_planner.dart';

/// Фоновая работа приложения: реагирует на каждое изменение данных и на
/// возвращение на экран.
class SystemHost extends ConsumerStatefulWidget {
  const SystemHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SystemHost> createState() => _SystemHostState();
}

class _SystemHostState extends ConsumerState<SystemHost>
    with WidgetsBindingObserver {
  static const _syncInterval = Duration(minutes: 10);

  final _events = Queue<SystemEvent>();
  var _showing = false;
  var _notificationsReady = false;
  var _started = false;
  DateTime? _lastSync;
  World? _pending;
  var _working = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    ref.read(worldRepositoryProvider).refresh();
    unawaited(_syncExternal());
  }

  /// Обрабатывает срезы по одному; из накопившихся берёт последний.
  Future<void> _onWorld(World world) async {
    _pending = world;
    if (_working) return;
    _working = true;
    try {
      for (var next = _pending; next != null; next = _pending) {
        _pending = null;
        await _process(next);
      }
    } finally {
      _working = false;
    }
  }

  Future<void> _process(World world) async {
    if (!mounted) return;
    if (!world.settings.welcomed) await _welcome();
    if (!mounted) return;
    final events = await ref.read(progressServiceProvider).settle(world);
    if (!mounted) return;
    await _guard('уведомления', () async {
      final notifications = ref.read(notificationServiceProvider);
      if (!_notificationsReady) {
        await notifications.init();
        _notificationsReady = true;
      }
      await notifications.reschedule(
        planNotifications(world, ref.read(nowProvider)()),
      );
      if (world.settings.notificationsEnabled) {
        for (final event in events) {
          await notifications.showEvent(event);
        }
      }
    });
    if (!mounted) return;
    await _guard(
      'виджет',
      () => ref.read(homeWidgetServiceProvider).update(world),
    );
    if (!mounted) return;
    _events.addAll(events);
    unawaited(_showEvents());

    if (!_started) {
      _started = true;
      unawaited(_guard('копия', () => _weeklyBackup(world)));
      unawaited(_syncExternal());
    }
  }

  /// Первый запуск: сначала объясняем, зачем уведомления, потом спрашиваем.
  Future<void> _welcome() async {
    final settings = ref.read(settingsRepositoryProvider);
    final notifications = ref.read(notificationServiceProvider);
    await showSystemWindow(
      context,
      title: 'Система выбрала тебя',
      body:
          'Каждый день Система выдаёт квесты. Закрывай все, и стрик растёт. '
          'Пропустишь день, получишь штрафной квест. '
          'Система будет напоминать уведомлениями, разреши их.',
    );
    await settings.update((s) => s.copyWith(welcomed: true));
    await _guard('уведомления', () async {
      await notifications.init();
      _notificationsReady = true;
      await notifications.requestPermission();
    });
  }

  Future<void> _weeklyBackup(World world) async {
    final last = world.settings.lastWeeklyBackup;
    final now = ref.read(nowProvider)();
    if (last != null && now.difference(last) < const Duration(days: 7)) return;
    final settings = ref.read(settingsRepositoryProvider);
    await ref.read(backupServiceProvider).createLocal(BackupKind.weekly);
    await settings.update((s) => s.copyWith(lastWeeklyBackup: () => now));
  }

  /// Codeforces и Health. Ошибки сети здесь молчат: пользователь ничего не
  /// просил. Ручная синхронизация в настройках о них сообщает.
  Future<void> _syncExternal() async {
    final world = ref.read(worldProvider).value;
    final now = ref.read(nowProvider)();
    if (world == null) return;
    if (_lastSync case final last? when now.difference(last) < _syncInterval) {
      return;
    }
    _lastSync = now;
    final codeforces = ref.read(codeforcesSyncProvider);
    final health = ref.read(healthSyncProvider);
    try {
      await codeforces.sync(world.firstDay);
    } on CodeforcesException catch (error) {
      debugPrint('Codeforces: $error');
      // Без связи пробуем снова при следующем открытии.
      _lastSync = null;
    }
    await _guard('Health', () => health.sync(world.firstDay));
  }

  Future<void> _showEvents() async {
    if (_showing) return;
    _showing = true;
    try {
      while (_events.isNotEmpty && mounted) {
        final event = _events.removeFirst();
        final (title, body) = describeEvent(event);
        unawaited(HapticFeedback.heavyImpact());
        await showSystemWindow(
          context,
          title: title,
          body: body,
          tone: event is DayFailedEvent
              ? WindowTone.penalty
              : WindowTone.victory,
        );
      }
    } finally {
      _showing = false;
    }
  }

  /// Вспомогательная служба не должна ронять приложение: нативный плагин
  /// может быть недоступен, а квесты обязаны работать.
  Future<void> _guard(String name, Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException catch (error) {
      debugPrint('Ошибка ($name): ${error.code}');
    } on MissingPluginException {
      debugPrint('Недоступно: $name');
    } on FileSystemException catch (error) {
      debugPrint('Ошибка диска ($name): ${error.message}');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(worldProvider, (_, state) {
      if (state.value case final world? when !state.isLoading) {
        unawaited(_onWorld(world));
      }
    });
    return widget.child;
  }
}
