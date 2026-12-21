import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sistema/core/database/database_opener.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/widgets/system_widgets.dart';

/// База не открылась. Ничего не удаляем, а даём забрать файл базы.
class StartupErrorScreen extends StatelessWidget {
  const StartupErrorScreen({required this.error, super.key});

  final Object error;

  Future<void> _share() async {
    final support = await getApplicationSupportDirectory();
    final candidates = [
      File(p.join(support.path, databaseFileName)),
      // Свежие записи могут лежать в журнале WAL.
      File(p.join(support.path, '$databaseFileName-wal')),
    ];
    final files = [
      for (final file in candidates)
        if (await file.exists()) XFile(file.path),
    ];
    if (files.isEmpty) return;
    await SharePlus.instance.share(ShareParams(files: files));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    theme: buildSystemTheme(),
    debugShowCheckedModeBanner: false,
    home: Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(pagePadding),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('База не открылась', style: SystemText.title),
              const SizedBox(height: 12),
              Text(
                'Данные не удалены. Не удаляй приложение: установи '
                'исправленную сборку поверх этой.',
                style: SystemText.body,
              ),
              const SizedBox(height: 12),
              Text('$error', style: SystemText.dataMuted),
              const SizedBox(height: 24),
              SystemButton(
                label: 'Сохранить файл базы',
                kind: SystemButtonKind.quiet,
                onPressed: _share,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
