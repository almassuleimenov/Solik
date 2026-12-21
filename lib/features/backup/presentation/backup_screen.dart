import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/core/widgets/system_window.dart';
import 'package:sistema/features/backup/data/backup_codec.dart';
import 'package:sistema/features/backup/data/backup_service.dart';

/// Экспорт, импорт, автоматические копии и сброс прогресса.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  late Future<List<BackupFile>> _files = _service.listLocal();

  BackupService get _service => ref.read(backupServiceProvider);

  void _reload() {
    // Блок, а не стрелка: стрелка вернула бы Future, а это запрещено.
    setState(() {
      _files = _service.listLocal();
    });
  }

  Future<void> _export() async {
    final file = await _service.exportTo(await getTemporaryDirectory());
    await _share(file.path);
  }

  Future<void> _share(String path) async {
    // На iPad меню «Поделиться» требует точку привязки.
    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path, mimeType: 'application/json')],
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & const Size(1, 1),
      ),
    );
  }

  Future<void> _import() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'JSON',
          extensions: ['json'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null) return;
    try {
      await _confirmAndRestore(utf8.decode(await file.readAsBytes()));
    } on FormatException {
      _tell('Файл не читается: это не текст.');
    }
  }

  Future<void> _confirmAndRestore(String source) async {
    final BackupDocument document;
    try {
      document = _service.parse(source);
    } on BackupException catch (error) {
      _tell(error.message);
      return;
    }
    if (!mounted) return;
    final date = Day.fromDateTime(document.exportedAt.toLocal());
    final agreed = await showSystemWindow(
      context,
      title: 'Заменить данные?',
      body:
          'Копия от ${formatDayShort(date)} ${date.year}, '
          'записей: ${document.rowCount}. Текущие данные будут заменены, '
          'но перед этим Система сохранит их копию.',
      confirm: 'Заменить данные',
      cancel: 'Отмена',
    );
    if (!agreed) return;
    try {
      await _service.restore(document);
      _tell('Данные восстановлены.');
    } on BackupException catch (error) {
      _tell('${error.message} Текущие данные не изменены.');
    } on Exception {
      _tell('Копию не удалось применить. Текущие данные не изменены.');
    }
    if (mounted) _reload();
  }

  Future<void> _reset() async {
    final first = await showSystemWindow(
      context,
      title: 'Сбросить прогресс?',
      body:
          'Уровень, стрик, история, доходы, боссы и титулы исчезнут. '
          'Настройки и нормы останутся.',
      confirm: 'Продолжить',
      cancel: 'Отмена',
      tone: WindowTone.penalty,
    );
    if (!first || !mounted) return;
    final second = await showSystemWindow(
      context,
      title: 'Точно начать с нуля?',
      body: 'Перед сбросом Система сохранит копию: её можно вернуть отсюда.',
      confirm: 'Сбросить прогресс',
      cancel: 'Отмена',
      tone: WindowTone.penalty,
    );
    if (!second) return;
    // Если копия не записалась, исключение не даст дойти до сброса.
    await _service.createLocal(BackupKind.beforeReset);
    await ref.read(settingsRepositoryProvider).resetProgress();
    _tell('Прогресс сброшен. Копия сохранена.');
    if (mounted) _reload();
  }

  void _tell(String message) {
    if (mounted) showMessage(context, message);
  }

  /// Диск переполнен или системный диалог недоступен: сообщаем, а не молчим.
  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on PlatformException {
      _tell('iOS не дал выполнить действие. Попробуй ещё раз.');
    } on Exception catch (error) {
      _tell('Не получилось: $error');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Копии и сброс')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
      children: [
        Text(
          'Копия содержит всё: историю, доходы, заметки. '
          'Храни её там, где читаешь только ты.',
          style: SystemText.small,
        ),
        const SizedBox(height: 16),
        SystemButton(label: 'Сохранить копию', onPressed: () => _run(_export)),
        const SizedBox(height: 8),
        SystemButton(
          label: 'Восстановить из файла',
          kind: SystemButtonKind.quiet,
          onPressed: () => _run(_import),
        ),
        const SectionTitle('На этом iPhone'),
        FutureBuilder(
          future: _files,
          builder: (context, snapshot) {
            final files = snapshot.data ?? const <BackupFile>[];
            if (files.isEmpty) {
              return Text(
                'Первая автоматическая копия появится сама. '
                'Хранятся четыре последние недели.',
                style: SystemText.small,
              );
            }
            return Column(
              children: [
                for (final file in files)
                  SystemRow(
                    title: file.kind.label,
                    subtitle:
                        '${formatDayShort(Day.fromDateTime(file.modified))}, '
                        '${formatTime(file.modified)}',
                    trailing: IconButton(
                      tooltip: 'Поделиться копией',
                      onPressed: () => _run(() => _share(file.file.path)),
                      icon: const Icon(Icons.ios_share, size: 20),
                    ),
                    onTap: () => _run(
                      () async =>
                          _confirmAndRestore(await file.file.readAsString()),
                    ),
                  ),
              ],
            );
          },
        ),
        const SectionTitle('Сброс'),
        SystemButton(
          label: 'Сбросить прогресс',
          kind: SystemButtonKind.danger,
          onPressed: () => _run(_reset),
        ),
      ],
    ),
  );
}
