import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/features/game/data/progress_service.dart';
import 'package:sistema/features/notifications/data/notification_service.dart';
import 'package:sistema/features/notifications/domain/notification_planner.dart';

/// Папка для снимков экранов: `flutter test --dart-define=SHOTS=путь`.
/// Без неё тесты только проверяют, что вёрстка не ломается.
const _shots = String.fromEnvironment('SHOTS');

Future<void> loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('ru');
  Future<void> load(String family, ByteData data) =>
      (FontLoader(family)..addFont(Future.value(data))).load();
  await load('Geist', await rootBundle.load('assets/fonts/Geist.ttf'));
  await load('Geist Mono', await rootBundle.load('assets/fonts/GeistMono.ttf'));
  await load(
    'MaterialIcons',
    await rootBundle.load('fonts/MaterialIcons-Regular.otf'),
  );
}

void usePhone(WidgetTester tester, Size size) {
  tester.view
    ..devicePixelRatio = 2
    ..physicalSize = size * 2;
  addTearDown(tester.view.reset);
}

Widget themed(Widget child) => MaterialApp(
  theme: buildSystemTheme(),
  debugShowCheckedModeBanner: false,
  locale: const Locale('ru'),
  supportedLocales: const [Locale('ru')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: child,
);

Future<void> shoot(WidgetTester tester, String name) async {
  if (_shots.isEmpty) return;
  final view = tester.binding.renderViews.single;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(view.paintBounds);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$_shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

class FakeNotifications implements NotificationService {
  final events = <SystemEvent>[];
  List<PlannedNotification> plan = [];
  var asked = 0;

  @override
  Future<void> init() async {}

  @override
  Future<bool> requestPermission() async {
    asked++;
    return true;
  }

  @override
  Future<void> reschedule(List<PlannedNotification> plan) async =>
      this.plan = plan;

  @override
  Future<void> showEvent(SystemEvent event) async => events.add(event);
}
