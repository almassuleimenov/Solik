import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/database/database_opener.dart';
import 'package:sistema/features/backup/data/backup_service.dart';
import 'package:sistema/features/bosses/data/boss_repository.dart';
import 'package:sistema/features/codeforces/data/codeforces_sync.dart';
import 'package:sistema/features/game/data/day_repository.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/game/data/world_repository.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/health/data/health_sync.dart';
import 'package:sistema/features/home_widget/data/home_widget_service.dart';
import 'package:sistema/features/notifications/data/notification_service.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';
import 'package:sistema/features/reflection/data/reflection_repository.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

// Корень зависимостей. База и папка данных подставляются в main() и в тестах.

final databaseProvider = Provider<AppDatabase>(
  (ref) => throw StateError('databaseProvider не переопределён'),
);

final supportDirectoryProvider = Provider<Directory>(
  (ref) => throw StateError('supportDirectoryProvider не переопределён'),
);

/// Текущее время. В тестах подменяется.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final dayRepositoryProvider = Provider(
  (ref) => DayRepository(ref.watch(databaseProvider)),
);

final settingsRepositoryProvider = Provider(
  (ref) => SettingsRepository(
    ref.watch(databaseProvider),
    ref.watch(dayRepositoryProvider),
  ),
);

final questRepositoryProvider = Provider(
  (ref) => QuestRepository(ref.watch(databaseProvider), ref.watch(nowProvider)),
);

final bossRepositoryProvider = Provider(
  (ref) => BossRepository(ref.watch(databaseProvider)),
);

final reflectionRepositoryProvider = Provider(
  (ref) =>
      ReflectionRepository(ref.watch(databaseProvider), ref.watch(nowProvider)),
);

final progressServiceProvider = Provider(
  (ref) => ProgressService(
    ref.watch(databaseProvider),
    ref.watch(settingsRepositoryProvider),
  ),
);

final backupServiceProvider = Provider(
  (ref) => BackupService(
    ref.watch(databaseProvider),
    backupDirectory(ref.watch(supportDirectoryProvider)),
    ref.watch(nowProvider),
  ),
);

final codeforcesSyncProvider = Provider((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return CodeforcesSync(
    ref.watch(databaseProvider),
    ref.watch(settingsRepositoryProvider),
    CodeforcesApi(client),
    ref.watch(nowProvider),
  );
});

final healthSyncProvider = Provider(
  (ref) => HealthSync(
    ref.watch(databaseProvider),
    ref.watch(settingsRepositoryProvider),
    ref.watch(nowProvider),
  ),
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => LocalNotificationService(),
);

final homeWidgetServiceProvider = Provider((ref) => HomeWidgetService());

final worldRepositoryProvider = Provider((ref) {
  final repository = WorldRepository(
    ref.watch(databaseProvider),
    ref.watch(dayRepositoryProvider),
    ref.watch(settingsRepositoryProvider),
    ref.watch(nowProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// Единственный источник данных для экранов.
final worldProvider = StreamProvider<World>(
  (ref) => ref.watch(worldRepositoryProvider).watch(),
);
