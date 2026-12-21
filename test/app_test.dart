import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/backup/presentation/backup_screen.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/game/domain/quest_category.dart';

import 'support.dart';
import 'ui_support.dart';

/// Приложение целиком: настоящая база, поддельные уведомления.
class _Harness {
  _Harness(this.tester, this.app, this.support);

  final WidgetTester tester;
  final TestApp app;
  final Directory support;
  final notifications = FakeNotifications();

  Future<void> start([Widget home = const SistemaApp()]) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(app.db),
          supportDirectoryProvider.overrideWithValue(support),
          nowProvider.overrideWithValue(() => app.now),
          notificationServiceProvider.overrideWithValue(notifications),
        ],
        child: home,
      ),
    );
    await settle();
  }

  /// База отвечает в настоящем времени, анимации идут в тестовом.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(tester.takeException(), isNull);
  }

  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
  }
}

Future<_Harness> _harness(
  WidgetTester tester, {
  bool welcomed = true,
  DateTime? now,
}) async {
  usePhone(tester, const Size(393, 852));
  final app = TestApp(now: now);
  final support = tempDir();
  await tester.runAsync(() async {
    await app.load();
    if (welcomed) await app.settings.update((s) => s.copyWith(welcomed: true));
  });
  return _Harness(tester, app, support);
}

Finder _button(String label) => find.widgetWithText(SystemButton, label);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('первый запуск: приветствие, затем запрос уведомлений', (
    tester,
  ) async {
    final h = await _harness(tester, welcomed: false);
    debugDisableShadows = false;
    await h.start();
    expect(find.text('Система выбрала тебя'), findsOneWidget);
    expect(h.notifications.asked, 0);
    await shoot(tester, 'app_welcome');
    await h.tap(_button('Принять'));
    expect(find.text('Система выбрала тебя'), findsNothing);
    expect(h.notifications.asked, 1);
    expect(h.notifications.plan, isNotEmpty);
    await h.close();
    debugDisableShadows = true;
  });

  testWidgets('запись через лист обновляет квест', (tester) async {
    final h = await _harness(tester);
    await h.start();
    await h.tap(find.text('Отжимания'));
    await shoot(tester, 'app_log_amount');
    await h.tap(_button('Записать'));
    expect(find.text('Введи число больше нуля'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '30');
    await h.tap(_button('Записать'));
    expect(find.text('30 / 30 раз'), findsOneWidget);
    await h.close();
  });

  testWidgets('закрытие последнего квеста показывает окна Системы', (
    tester,
  ) async {
    final h = await _harness(tester);
    await tester.runAsync(() async {
      final today = (await h.app.load()).today;
      await h.app.completeDay(today);
    });
    await h.start();
    expect(find.text('[Система]'), findsOneWidget);
    expect(h.notifications.events.whereType<LevelUpEvent>(), isNotEmpty);
    await shoot(tester, 'app_event');
    for (var i = 0; i < h.notifications.events.length; i++) {
      await h.tap(_button('Принять'));
    }
    expect(find.text('[Система]'), findsNothing);
    expect(find.textContaining('День закрыт'), findsOneWidget);
    await h.close();
  });

  testWidgets('пропуск дня: предупреждение один раз и штрафной квест', (
    tester,
  ) async {
    final h = await _harness(tester);
    h.app.now = DateTime(2026, 3, 3, 9);
    await h.start();
    expect(find.text('Ежедневный квест провален'), findsOneWidget);
    await shoot(tester, 'app_penalty');
    await h.tap(_button('Принять'));
    expect(find.text('Штрафной квест'), findsOneWidget);
    await h.close();
    await h.start();
    expect(find.text('Ежедневный квест провален'), findsNothing);
    await h.close();
  });

  testWidgets('заметка сохраняется и обновляется извне', (tester) async {
    final h = await _harness(tester);
    await h.start();
    final field = find.widgetWithText(
      TextField,
      'Что получилось сегодня, мысль дня',
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(field, 300);
    await tester.enterText(field, 'первая');
    await tester.pump(const Duration(seconds: 1));
    await h.settle();
    final today = (await tester.runAsync(h.app.load))!.today;
    final saved = (await tester.runAsync(h.app.load))!;
    expect(saved.days[today]!.note, 'первая');
    await tester.runAsync(() => h.app.quests.setNote(today, 'из копии'));
    await h.settle();
    expect(find.text('из копии'), findsOneWidget);
    await h.close();
  });

  testWidgets('сон: отбой и подъём', (tester) async {
    final h = await _harness(tester);
    await h.start();
    await h.tap(find.textContaining('Лечь до'));
    await shoot(tester, 'app_sleep');
    await h.tap(_button('Записать сон'));
    expect(find.textContaining('отбой в'), findsOneWidget);
    await h.close();
  });

  testWidgets('задача и босс создаются из форм', (tester) async {
    final h = await _harness(tester);
    await h.start();
    await h.tap(find.text('Задачи'));
    await tester.enterText(find.byType(TextField).at(1), 'Theatre Square');
    await shoot(tester, 'app_problem');
    await h.tap(_button('Засчитать задачу'));
    expect(find.text('1 / 2 задач'), findsOneWidget);

    await h.tap(find.text('Боссы'));
    await h.tap(_button('Вызвать босса'));
    await shoot(tester, 'app_boss_form');
    await h.tap(_button('Вызвать босса').last);
    expect(find.text('Назови цель'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Цель'), 'IELTS');
    await tester.enterText(find.widgetWithText(TextField, 'Победа при'), '7');
    await h.tap(_button('Вызвать босса').last);
    expect(find.text('IELTS'), findsOneWidget);
    await h.close();
  });

  testWidgets('сброс: два подтверждения и копия перед ним', (tester) async {
    final h = await _harness(tester);
    await tester.runAsync(() => h.app.add(ItemIds.english, 30));
    await h.start(themed(const BackupScreen()));
    await h.tap(_button('Сбросить прогресс'));
    await h.tap(_button('Продолжить'));
    expect(find.text('Точно начать с нуля?'), findsOneWidget);
    await h.tap(_button('Сбросить прогресс').last);
    await tester.runAsync(() async {
      expect(await h.app.db.select(h.app.db.entries).get(), isEmpty);
    });
    expect(find.text('Прогресс сброшен. Копия сохранена.'), findsOneWidget);
    final files = h.support.listSync(recursive: true).whereType<File>();
    expect(files, hasLength(1));
    await shoot(tester, 'app_backup');
    await h.close();
  });
}
