import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/widgets/pickers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/settings/presentation/edit_value.dart';

/// Нормы, вес XP и справочники одной категории.
class CategoryScreen extends ConsumerWidget {
  const CategoryScreen({required this.category, super.key});

  final QuestCategory category;

  @override
  Widget build(BuildContext context, WidgetRef ref) => WorldBuilder(
    builder: (context, world) {
      final row = world.categories.firstWhere((c) => c.id == category.id);
      final items = world.items.where(
        (i) => i.categoryId == category.id && !i.archived,
      );
      final repository = ref.read(settingsRepositoryProvider);
      Future<void> update(CategoriesCompanion change) =>
          repository.updateCategory(category, change, world.today);
      return Scaffold(
        appBar: AppBar(title: Text(category.label)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
          children: [
            Text(
              'Изменения действуют с сегодняшнего дня. '
              'Прошлые дни остаются со своими нормами.',
              style: SystemText.small,
            ),
            const SizedBox(height: 8),
            SystemRow(
              title: 'Категория включена',
              trailing: Switch(
                value: row.enabled,
                onChanged: (v) =>
                    update(CategoriesCompanion(enabled: Value(v))),
              ),
            ),
            SystemRow(
              title: 'Вес XP',
              subtitle: '1 — обычный, 2 — вдвое больше опыта',
              value: formatNumber(row.xpWeight),
              onTap: () async {
                final value = await editNumber(
                  context,
                  title: 'Вес XP',
                  label: 'От 0,1 до 5',
                  initial: row.xpWeight,
                );
                if (value != null) {
                  await update(
                    CategoriesCompanion(
                      xpWeight: Value(value.clamp(0.1, 5).toDouble()),
                    ),
                  );
                }
              },
            ),
            if (category != QuestCategory.vitality)
              SystemRow(
                title: 'Достаточно одного пункта',
                subtitle: 'Иначе для закрытия нужны все',
                trailing: Switch(
                  value: row.anyItem,
                  onChanged: (v) =>
                      update(CategoriesCompanion(anyItem: Value(v))),
                ),
              ),
            const SectionTitle('Дневные нормы'),
            for (final item in items) _ItemRow(world: world, item: item),
            if (category == QuestCategory.strength) ...[
              const SizedBox(height: 12),
              SystemButton(
                label: 'Добавить упражнение',
                kind: SystemButtonKind.quiet,
                onPressed: () => showSystemSheet<void>(
                  context,
                  title: 'Упражнение',
                  builder: (_) => _NewItemForm(world: world),
                ),
              ),
            ],
            if (category == QuestCategory.intellect)
              _Catalog(
                title: 'Предметы',
                addLabel: 'Добавить предмет',
                entries: [
                  for (final s in world.subjects)
                    if (!s.archived) (s.id, s.name),
                ],
                onAdd: repository.addSubject,
                onArchive: repository.archiveSubject,
              ),
            if (category == QuestCategory.wealth)
              _Catalog(
                title: 'Проекты',
                addLabel: 'Добавить проект',
                entries: [
                  for (final p in world.projects)
                    if (!p.archived) (p.id, p.name),
                ],
                onAdd: repository.addProject,
                onArchive: repository.archiveProject,
              ),
          ],
        ),
      );
    },
  );
}

class _ItemRow extends ConsumerWidget {
  const _ItemRow({required this.world, required this.item});

  final World world;
  final QuestItemRow item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.read(settingsRepositoryProvider);
    Future<void> update(QuestItemsCompanion change) =>
        repository.updateItem(item.id, change, world.today);

    if (item.unit == bedtimeUnit) {
      return TimeRow(
        title: 'Лечь до',
        minutes: minuteOfDayFromNoon(item.target.round()),
        onChanged: (minutes) {
          // Цель «лечь в 14:00» бессмысленна и ломает сравнение времени.
          if (minutes >= 10 * 60 && minutes < 18 * 60) {
            showMessage(context, 'Время сна: между 18:00 и 10:00.');
            return;
          }
          update(
            QuestItemsCompanion(
              target: Value(minutesAfterNoon(minutes).toDouble()),
            ),
          );
        },
      );
    }
    final isCustom = item.id.startsWith('custom_');
    return SystemRow(
      title: item.name,
      subtitle: '${formatAmount(item.target, item.unit)} в день',
      color: item.enabled ? null : SystemColors.muted,
      onTap: () async {
        final value = await editNumber(
          context,
          title: item.name,
          label: 'Норма, ${item.unit}',
          initial: item.target,
        );
        if (value != null) {
          await update(QuestItemsCompanion(target: Value(value)));
        }
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isCustom)
            IconButton(
              tooltip: 'Убрать упражнение',
              onPressed: () =>
                  update(const QuestItemsCompanion(archived: Value(true))),
              icon: Icon(Icons.close, size: 20, color: SystemColors.muted),
            ),
          Switch(
            value: item.enabled,
            onChanged: (v) => update(QuestItemsCompanion(enabled: Value(v))),
          ),
        ],
      ),
    );
  }
}

class _NewItemForm extends ConsumerStatefulWidget {
  const _NewItemForm({required this.world});

  final World world;

  @override
  ConsumerState<_NewItemForm> createState() => _NewItemFormState();
}

class _NewItemFormState extends ConsumerState<_NewItemForm> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  var _unit = 'раз';
  String? _nameError;
  String? _targetError;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final target = parseNumber(_target.text);
    setState(() {
      _nameError = _name.text.trim().isEmpty ? 'Назови упражнение' : null;
      _targetError = target == null || target <= 0
          ? 'Введи число больше нуля'
          : null;
    });
    if (_nameError != null || _targetError != null || target == null) return;
    await ref
        .read(settingsRepositoryProvider)
        .addItem(
          category: QuestCategory.strength,
          name: _name.text.trim(),
          unit: _unit,
          target: target,
          now: ref.read(nowProvider)(),
          today: widget.world.today,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Название',
          errorText: _nameError,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _target,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Норма в день',
          errorText: _targetError,
        ),
      ),
      const SizedBox(height: 12),
      ChoiceRow<String>(
        values: const ['раз', 'мин', 'км'],
        selected: _unit,
        label: (value) => value,
        onSelected: (value) => setState(() => _unit = value),
      ),
      const SizedBox(height: 24),
      SystemButton(label: 'Добавить упражнение', onPressed: _save),
    ],
  );
}

class _Catalog extends StatelessWidget {
  const _Catalog({
    required this.title,
    required this.addLabel,
    required this.entries,
    required this.onAdd,
    required this.onArchive,
  });

  final String title;
  final String addLabel;
  final List<(int, String)> entries;
  final Future<void> Function(String name) onAdd;
  final Future<void> Function(int id) onArchive;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(title),
      if (entries.isEmpty)
        Text(
          'Пока пусто. Добавленное можно выбирать при записи.',
          style: SystemText.small,
        ),
      for (final (id, name) in entries)
        SystemRow(
          title: name,
          trailing: IconButton(
            tooltip: 'Убрать: $name',
            onPressed: () => onArchive(id),
            icon: Icon(Icons.close, size: 20, color: SystemColors.muted),
          ),
        ),
      const SizedBox(height: 12),
      SystemButton(
        label: addLabel,
        kind: SystemButtonKind.quiet,
        onPressed: () async {
          final name = await editText(
            context,
            title: addLabel,
            label: 'Название',
          );
          if (name != null && name.isNotEmpty) await onAdd(name);
        },
      ),
    ],
  );
}
