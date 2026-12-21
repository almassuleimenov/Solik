import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/game_clock.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/features/codeforces/data/codeforces_sync.dart';
import 'package:sistema/features/codeforces/domain/codeforces_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/health/domain/health_mapping.dart';
import 'package:sistema/features/notifications/domain/notification_planner.dart';

import 'support.dart';

Map<String, Object?> _submission(
  int contest,
  String index,
  DateTime at, {
  String verdict = 'OK',
}) => {
  'verdict': verdict,
  'creationTimeSeconds': at.millisecondsSinceEpoch ~/ 1000,
  'problem': {
    'contestId': contest,
    'index': index,
    'name': 'Задача',
    'rating': 1500,
    'tags': ['dp', 'math'],
  },
};

http.Response _ok(Object result) => http.Response(
  jsonEncode({'status': 'OK', 'result': result}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  setUpAll(() => initializeDateFormatting('ru'));

  group('Codeforces', () {
    CodeforcesSync sync(TestApp app, http.Client client) => CodeforcesSync(
      app.db,
      app.settings,
      CodeforcesApi(client),
      () => app.now,
      pageDelay: Duration.zero,
    );

    MockClient client(List<Map<String, Object?>> submissions) =>
        MockClient((request) async {
          if (request.url.path.endsWith('user.info')) {
            return _ok([
              {'handle': 'x', 'rating': 1650},
            ]);
          }
          final from = int.parse(request.url.queryParameters['from']!) - 1;
          final count = int.parse(request.url.queryParameters['count']!);
          return _ok(submissions.skip(from).take(count).toList());
        });

    test('засчитывает только принятые, без дублей и по игровым дням', () async {
      final app = TestApp(now: DateTime(2026, 3, 3, 12));
      final day = (await app.load()).today;
      await app.settings.update((s) => s.copyWith(cfHandle: 'x'));
      final api = client([
        _submission(1, 'C', DateTime(2026, 3, 4, 2)),
        _submission(1, 'A', DateTime(2026, 3, 3, 11)),
        _submission(1, 'A', DateTime(2026, 3, 3, 10)),
        _submission(1, 'B', DateTime(2026, 3, 3, 9), verdict: 'WRONG_ANSWER'),
        _submission(2, 'A', DateTime(2026, 3, 1, 9)),
      ]);
      app.now = DateTime(2026, 3, 4, 3);

      final result = await sync(app, api).sync(day);
      expect(result!.added, 2);
      expect((await sync(app, api).sync(day))!.added, 0);

      final world = await app.load();
      // Решено в 02:00 четвёртого числа: это ещё третье.
      expect(world.amountsOf(day)[ItemIds.solved], 2);
      expect(world.settings.cfRating, 1650);
      expect(world.entries.first.source, 'codeforces');
    });

    test('задача, введённая вручную по ссылке, не дублируется', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      await app.settings.update((s) => s.copyWith(cfHandle: 'x'));
      await app.quests.addProblem(
        day: day,
        platform: 'Codeforces',
        url: 'https://codeforces.com/contest/7/problem/a',
      );
      final result = await sync(
        app,
        client([_submission(7, 'A', app.now)]),
      ).sync(day);
      expect(result!.added, 0);
    });

    test('листает страницы, пока не дойдёт до первого дня', () async {
      final app = TestApp(now: DateTime(2026, 3, 2, 23));
      final day = (await app.load()).today;
      await app.settings.update((s) => s.copyWith(cfHandle: 'x'));
      final api = client([
        for (var i = 0; i < 450; i++)
          _submission(
            1000 + i,
            'A',
            DateTime(2026, 3, 2, 22).subtract(Duration(minutes: i)),
          ),
      ]);
      expect((await sync(app, api).sync(day))!.added, 450);
    });

    test('без хэндла запросов нет', () async {
      final app = TestApp();
      final never = MockClient((_) => throw StateError('запрос'));
      expect(await sync(app, never).sync(Day(2026, 3, 2)), isNull);
    });

    test('сбои сети превращаются в понятную ошибку', () async {
      final app = TestApp();
      final day = (await app.load()).today;
      await app.settings.update((s) => s.copyWith(cfHandle: 'x'));
      final failures = <MockClient>[
        MockClient((_) => throw const SocketException('offline')),
        MockClient((_) async => http.Response('<html>', 503)),
        MockClient(
          (_) async => http.Response(
            '{"status":"FAILED","comment":"handle not found"}',
            400,
          ),
        ),
      ];
      for (final failure in failures) {
        await expectLater(
          sync(app, failure).sync(day),
          throwsA(isA<CodeforcesException>()),
        );
      }
      expect((await app.load()).entries, isEmpty);
    });

    test('ключ из ссылок разного вида', () {
      expect(
        codeforcesKeyFromUrl('https://codeforces.com/contest/1700/problem/B1'),
        'cf:1700-B1',
      );
      expect(
        codeforcesKeyFromUrl('https://m1.codeforces.com/gym/100001/problem/C'),
        'cf:100001-C',
      );
      expect(codeforcesKeyFromUrl('https://atcoder.jp/contests/abc1'), isNull);
      expect(codeforcesKeyFromUrl('https://evilcodeforces.com.x/a'), isNull);
      expect(codeforcesKeyFromUrl('::'), isNull);
    });
  });

  group('Уведомления', () {
    Iterable<PlannedNotification> on(
      List<PlannedNotification> plan,
      Day day,
      String title,
    ) => plan.where(
      (n) => Day.fromDateTime(n.at) == day && n.title.contains(title),
    );

    test('незакрытый день: вечер, предупреждение за час и сон', () async {
      final app = TestApp();
      final world = await app.load();
      final plan = planNotifications(world, app.now);
      final evening = on(plan, world.today, 'не выполнен').single;
      expect(evening.at, DateTime(2026, 3, 2, 21));
      expect(evening.body, startsWith('Осталось 7 часов.'));
      expect(
        on(plan, world.today.next, 'Последнее').first.at,
        DateTime(2026, 3, 3, 3),
      );
      expect(
        on(plan, world.today.next, 'Пора спать').first.at,
        DateTime(2026, 3, 3),
      );
    });

    test('закрытый день: напоминаний на сегодня нет', () async {
      final app = TestApp();
      await app.completeDay((await app.load()).today);
      final world = await app.load();
      final plan = planNotifications(world, app.now);
      expect(on(plan, world.today, 'не выполнен'), isEmpty);
      expect(on(plan, world.today.next, 'получены'), hasLength(1));
      // Послезавтра: завтра ещё не закрыто, значит, будет штраф.
      expect(on(plan, world.today.addDays(2), 'штрафной'), hasLength(1));
    });

    test('после пропуска утром приходит штрафной квест с нормой', () async {
      final app = TestApp();
      await app.load();
      app.now = DateTime(2026, 3, 3, 5);
      final world = await app.load();
      final morning = on(
        planNotifications(world, app.now),
        world.today,
        'штрафной',
      ).single;
      expect(morning.body, contains('45 раз'));
    });

    test('в день отдыха квесты не напоминают о себе', () async {
      final app = TestApp(now: DateTime(2026, 3, 2, 5));
      final today = (await app.load()).today;
      await app.quests.setRest(today, rest: true, limit: 1);
      final plan = planNotifications(await app.load(), app.now);
      expect(on(plan, today, 'получены'), isEmpty);
      expect(on(plan, today, 'не выполнен'), isEmpty);
      expect(on(plan, today.next, 'получены'), hasLength(1));
    });

    test('рефлексия: в воскресенье, если неделя не закрыта', () async {
      final app = TestApp();
      final world = await app.load();
      final sunday = IsoWeek.of(world.today).sunday;
      final plan = planNotifications(world, app.now);
      expect(on(plan, sunday, 'Неделя').single.at.hour, 20);
    });

    test('план помещается в лимит iOS и не содержит прошлого', () async {
      final app = TestApp(now: DateTime(2026, 3, 2, 4));
      final plan = planNotifications(await app.load(), app.now);
      expect(plan.length, lessThanOrEqualTo(64));
      expect(plan.every((n) => n.at.isAfter(app.now)), isTrue);
    });

    test('выключенные уведомления дают пустой план', () async {
      final app = TestApp();
      await app.settings.update((s) => s.copyWith(notificationsEnabled: false));
      expect(planNotifications(await app.load(), app.now), isEmpty);
    });
  });

  group('Apple Health', () {
    HealthSample sleep(DateTime a, DateTime b) =>
        HealthSample(id: '$a', kind: HealthSampleKind.sleep, start: a, end: b);

    test('фазы склеиваются, дневной сон не подменяет ночной', () {
      final nights = mapSleep([
        sleep(DateTime(2026, 3, 2, 14), DateTime(2026, 3, 2, 15)),
        sleep(DateTime(2026, 3, 2, 3), DateTime(2026, 3, 2, 7)),
        sleep(DateTime(2026, 3, 1, 23, 40), DateTime(2026, 3, 2, 2, 50)),
      ]);
      expect(nights[Day(2026, 3, 2)], (
        DateTime(2026, 3, 1, 23, 40),
        DateTime(2026, 3, 2, 7),
      ));
    });

    test('бег — километры, прочее — минуты зала', () {
      final start = DateTime(2026, 3, 2, 18);
      final entries = mapWorkouts([
        HealthSample(
          id: 'r',
          kind: HealthSampleKind.run,
          start: start,
          end: start.add(const Duration(minutes: 30)),
          meters: 5234,
        ),
        HealthSample(
          id: 'g',
          kind: HealthSampleKind.workout,
          start: start,
          end: start.add(const Duration(minutes: 50)),
        ),
      ], const GameClock());
      expect(entries.first.amount, 5.23);
      expect(entries.first.itemId, ItemIds.runKm);
      expect(entries.last.amount, 50);
      expect(entries.last.itemId, ItemIds.gymMinutes);
    });
  });

  test('русские форматы', () {
    expect(countDays(1), '1 день');
    expect(countDays(12), '12 дней');
    expect(countDays(23), '23 дня');
    expect(formatDayLong(Day(2026, 12, 21)), 'Понедельник, 21 декабря');
    expect(formatMonth(const YearMonth(2026, 12)), startsWith('Декабрь'));
    expect(formatWeekRange(IsoWeek.of(Day(2026, 12, 21))), '21–27 декабря');
    expect(formatNumber(2.5), '2,5');
    expect(formatNumber(3.0), '3');
    expect(parseNumber('1 500,5'), 1500.5);
    expect(parseNumber('abc'), isNull);
    expect(parseNumber('1e999'), isNull);
  });
}
