import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/features/codeforces/domain/codeforces_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/settings/data/settings_repository.dart';

/// Понятная пользователю причина, по которой синхронизация не удалась.
class CodeforcesException implements Exception {
  const CodeforcesException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Публичный API Codeforces, запросы идут прямо с устройства.
class CodeforcesApi {
  CodeforcesApi(this._client);

  static const _timeout = Duration(seconds: 15);

  final http.Client _client;

  Future<int?> rating(String handle) async {
    final result = await _get('user.info', {'handles': handle});
    final user = result is List ? result.firstOrNull : null;
    // У пользователя без рейтинговых раундов поля rating нет.
    return user is Map<String, dynamic> ? user['rating'] as int? : null;
  }

  /// Посылки от новых к старым; [from] считается с единицы.
  Future<List<Map<String, dynamic>>> submissions(
    String handle, {
    required int from,
    required int count,
  }) async {
    final result = await _get('user.status', {
      'handle': handle,
      'from': '$from',
      'count': '$count',
    });
    return result is List
        ? result.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  Future<Object?> _get(String method, Map<String, String> query) async {
    final http.Response response;
    try {
      response = await _client
          .get(Uri.https('codeforces.com', '/api/$method', query))
          .timeout(_timeout);
    } on SocketException {
      throw const CodeforcesException('Нет связи с Codeforces.');
    } on http.ClientException {
      throw const CodeforcesException('Нет связи с Codeforces.');
    } on TimeoutException {
      throw const CodeforcesException('Codeforces не отвечает.');
    }
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      // Во время технических работ вместо JSON приходит HTML-страница.
      throw const CodeforcesException('Codeforces временно недоступен.');
    }
    if (json is! Map<String, dynamic> || json['status'] != 'OK') {
      final comment = json is Map<String, dynamic> ? '${json['comment']}' : '';
      throw CodeforcesException(
        comment.contains('not found')
            ? 'Хэндл не найден на Codeforces.'
            : 'Codeforces вернул ошибку. Попробуй позже.',
      );
    }
    return json['result'];
  }
}

class CodeforcesSyncResult {
  const CodeforcesSyncResult({required this.added, required this.rating});
  final int added;
  final int? rating;
}

/// Переносит принятые решения в журнал квеста CP.
class CodeforcesSync {
  CodeforcesSync(
    this._db,
    this._settings,
    this._api,
    this._now, {
    this.pageDelay = const Duration(seconds: 2),
  });

  static const _pageSize = 200;
  static const _maxPages = 25;

  final AppDatabase _db;
  final SettingsRepository _settings;
  final CodeforcesApi _api;
  final DateTime Function() _now;

  /// API разрешает один запрос в две секунды.
  final Duration pageDelay;

  /// null, если хэндл не задан. [firstDay] — день установки приложения:
  /// решённое раньше в историю не попадает.
  Future<CodeforcesSyncResult?> sync(Day firstDay) async {
    final settings = await _settings.read();
    final handle = settings.cfHandle.trim();
    if (handle.isEmpty) return null;

    final rating = await _api.rating(handle);
    final clock = GameClock(dayEndMinutes: settings.dayEndMinutes);
    final started = _now();

    // Запас в три дня покрывает посылки, которые долго проверялись.
    final since = settings.cfSyncedAt?.subtract(const Duration(days: 3));
    final solves = <CodeforcesSolve>[];
    for (var page = 0; page < _maxPages; page++) {
      await Future<void>.delayed(pageDelay);
      final batch = await _api.submissions(
        handle,
        from: page * _pageSize + 1,
        count: _pageSize,
      );
      solves.addAll(batch.map(CodeforcesSolve.tryParse).nonNulls);
      if (batch.length < _pageSize) break;
      final oldest = batch.last['creationTimeSeconds'];
      if (oldest is! int) break;
      final time = DateTime.fromMillisecondsSinceEpoch(oldest * 1000);
      if (clock.dayOf(time).isBefore(firstDay)) break;
      if (since != null && time.isBefore(since)) break;
    }

    // От старых к новым: задача засчитывается в день первого решения.
    solves.sort((a, b) => a.solvedAt.compareTo(b.solvedAt));
    var added = 0;
    await _db.transaction(() async {
      // Пока шли запросы, пользователь мог сменить хэндл.
      if ((await _settings.read()).cfHandle.trim() != handle) return;
      for (final solve in solves) {
        final day = clock.dayOf(solve.solvedAt);
        if (day.isBefore(firstDay)) continue;
        final row = await _db
            .into(_db.entries)
            .insertReturningOrNull(
              EntriesCompanion.insert(
                date: day.iso,
                itemId: ItemIds.solved,
                categoryId: QuestCategory.agility.id,
                amount: 1,
                source: const Value('codeforces'),
                externalId: Value(solve.key),
                createdAt: solve.solvedAt,
                platform: const Value('Codeforces'),
                title: Value(solve.title),
                url: Value(solve.url),
                rating: Value(solve.rating),
                topic: Value(solve.tags.isEmpty ? null : solve.tags.join(', ')),
              ),
              mode: InsertMode.insertOrIgnore,
            );
        if (row != null) added++;
      }
      await _settings.update(
        (s) => s.copyWith(cfRating: () => rating, cfSyncedAt: () => started),
      );
    });
    return CodeforcesSyncResult(added: added, rating: rating);
  }
}
