import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/app/startup_error_screen.dart';
import 'package:sistema/core/database/database_opener.dart';
import 'package:sistema/core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Geist',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await initializeDateFormatting('ru');
  try {
    final support = await getApplicationSupportDirectory();
    final database = await openAppDatabase(support);
    // Открываем сразу: ошибка миграции должна показаться здесь, а не
    // превратиться в пустой экран.
    await database.customSelect('SELECT 1').get();
    runApp(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(database),
          supportDirectoryProvider.overrideWithValue(support),
        ],
        child: const SistemaApp(),
      ),
    );
  } on Object catch (error) {
    // Данные при этом не тронуты: файл базы и копии лежат на месте.
    runApp(StartupErrorScreen(error: error));
  }
}
