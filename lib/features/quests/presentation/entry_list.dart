import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';
import 'package:url_launcher/url_launcher.dart';

/// Записи дня с источником и удалением. [itemId] ограничивает одним пунктом.
class EntryList extends ConsumerWidget {
  const EntryList({required this.day, this.itemId, super.key});

  final Day day;
  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final world = ref.watch(worldProvider).requireValue;
    final entries = (world.entriesByDay[day] ?? const <EntryRow>[])
        .where((e) => itemId == null || e.itemId == itemId)
        .sortedBy((e) => e.createdAt);
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Записано'),
        for (final entry in entries) _EntryTile(world: world, entry: entry),
      ],
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const _EntryTile({required this.world, required this.entry});

  final World world;
  final EntryRow entry;

  String get _title {
    final item = world.items.firstWhereOrNull((i) => i.id == entry.itemId);
    return entry.title ??
        entry.platform ??
        '${item?.name ?? 'Запись'}: '
            '${formatAmount(entry.amount, item?.unit ?? '')}';
  }

  String get _details => [
    ?entry.activity,
    ?world.subjects.firstWhereOrNull((s) => s.id == entry.subjectId)?.name,
    ?world.projects.firstWhereOrNull((p) => p.id == entry.projectId)?.name,
    if (entry.rating != null) 'рейтинг ${entry.rating}',
    ?entry.topic,
    EntrySource.byName(entry.source).label,
  ].join(', ');

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final quests = ref.read(questRepositoryProvider);
    await quests.deleteEntry(entry.id);
    if (!context.mounted) return;
    showMessage(
      context,
      'Запись удалена',
      action: SnackBarAction(
        label: 'Вернуть',
        onPressed: () => quests.restoreEntry(entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = Uri.tryParse(entry.url ?? '');
    final canOpen = url != null && url.isScheme('https');
    return SystemRow(
      title: _title,
      subtitle: _details,
      onTap: canOpen
          ? () => launchUrl(url, mode: LaunchMode.externalApplication)
          : null,
      trailing: IconButton(
        tooltip: 'Удалить запись',
        onPressed: () => _delete(context, ref),
        icon: Icon(Icons.close, size: 20, color: SystemColors.muted),
      ),
    );
  }
}
