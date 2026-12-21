import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/pickers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';
import 'package:sistema/features/quests/presentation/entry_list.dart';

/// Открывает форму записи, подходящую пункту.
Future<void> showLogSheet(
  BuildContext context, {
  required World world,
  required Day day,
  required ItemNorm norm,
}) => showSystemSheet<void>(
  context,
  title: norm.isBedtime ? 'Сон' : norm.name,
  builder: (_) => switch (norm.itemId) {
    ItemIds.bedtime => SleepForm(day: day, isToday: day == world.today),
    ItemIds.solved => _ProblemForm(day: day),
    _ => _AmountForm(day: day, norm: norm),
  },
);

const _languageActivities = ['Слова', 'Грамматика', 'Аудирование', 'Говорение'];

class _AmountForm extends ConsumerStatefulWidget {
  const _AmountForm({required this.day, required this.norm});

  final Day day;
  final ItemNorm norm;

  @override
  ConsumerState<_AmountForm> createState() => _AmountFormState();
}

class _AmountFormState extends ConsumerState<_AmountForm> {
  final _amount = TextEditingController();
  String? _activity;
  int? _subject;
  int? _project;
  String? _error;

  ItemNorm get _norm => widget.norm;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  List<double> get _presets => switch (_norm.unit) {
    'мин' => [15, 25, 45, 60],
    'км' => [1, 2, 3, 5],
    'шт' => [1, 2, 3],
    'шагов' => [1000, 3000, 5000],
    _ => [5, 10, 20, 30],
  };

  Future<void> _save() async {
    final amount = parseNumber(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Введи число больше нуля');
      return;
    }
    await ref
        .read(questRepositoryProvider)
        .addEntry(
          day: widget.day,
          itemId: _norm.itemId,
          category: _norm.category,
          amount: amount,
          activity: _activity,
          subjectId: _subject,
          projectId: _project,
        );
    unawaited(HapticFeedback.mediumImpact());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final world = ref.watch(worldProvider).requireValue;
    final activities = switch (_norm.itemId) {
      ItemIds.korean => [..._languageActivities, 'TOPIK'],
      ItemIds.english => [..._languageActivities, 'IELTS'],
      _ => const <String>[],
    };
    final subjects = _norm.category == QuestCategory.intellect
        ? world.subjects.where((s) => !s.archived).toList()
        : const [];
    final projects = _norm.itemId == ItemIds.focusMinutes
        ? world.projects.where((p) => !p.archived).toList()
        : const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: SystemText.title,
          decoration: InputDecoration(
            labelText: 'Сколько, ${_norm.unit}',
            errorText: _error,
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 12),
        ChoiceRow<double>(
          values: _presets,
          selected: parseNumber(_amount.text),
          label: formatNumber,
          onSelected: (value) => setState(() {
            _amount.text = formatNumber(value);
            _error = null;
          }),
        ),
        if (activities.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Тип занятия', style: SystemText.small),
          const SizedBox(height: 8),
          ChoiceRow<String>(
            values: activities,
            selected: _activity,
            label: (value) => value,
            onSelected: (value) =>
                setState(() => _activity = _activity == value ? null : value),
          ),
        ],
        if (subjects.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Предмет', style: SystemText.small),
          const SizedBox(height: 8),
          ChoiceRow<int>(
            values: [for (final s in subjects) s.id as int],
            selected: _subject,
            label: (id) =>
                subjects.firstWhere((s) => s.id == id).name as String,
            onSelected: (id) =>
                setState(() => _subject = _subject == id ? null : id),
          ),
        ],
        if (projects.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Проект', style: SystemText.small),
          const SizedBox(height: 8),
          ChoiceRow<int>(
            values: [for (final p in projects) p.id as int],
            selected: _project,
            label: (id) =>
                projects.firstWhere((p) => p.id == id).name as String,
            onSelected: (id) =>
                setState(() => _project = _project == id ? null : id),
          ),
        ],
        const SizedBox(height: 24),
        SystemButton(label: 'Записать', onPressed: _save),
        EntryList(day: widget.day, itemId: _norm.itemId),
      ],
    );
  }
}

class _ProblemForm extends ConsumerStatefulWidget {
  const _ProblemForm({required this.day});

  final Day day;

  @override
  ConsumerState<_ProblemForm> createState() => _ProblemFormState();
}

class _ProblemFormState extends ConsumerState<_ProblemForm> {
  static const _platforms = ['Codeforces', 'AtCoder', 'LeetCode', 'Другое'];

  final _title = TextEditingController();
  final _rating = TextEditingController();
  final _topic = TextEditingController();
  var _platform = _platforms.first;

  @override
  void dispose() {
    _title.dispose();
    _rating.dispose();
    _topic.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _title.text.trim();
    final isUrl = RegExp('^https?://').hasMatch(name);
    try {
      await ref
          .read(questRepositoryProvider)
          .addProblem(
            day: widget.day,
            platform: _platform,
            title: isUrl ? '' : name,
            url: isUrl ? name : '',
            rating: int.tryParse(_rating.text.trim()),
            topic: _topic.text,
          );
      unawaited(HapticFeedback.mediumImpact());
      if (mounted) Navigator.pop(context);
    } on DuplicateEntryException {
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, 'Эта задача уже засчитана.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ChoiceRow<String>(
        values: _platforms,
        selected: _platform,
        label: (value) => value,
        onSelected: (value) => setState(() => _platform = value),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _title,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Название или ссылка'),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _rating,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Рейтинг'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _topic,
              decoration: const InputDecoration(labelText: 'Тема'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      SystemButton(label: 'Засчитать задачу', onPressed: _save),
      EntryList(day: widget.day, itemId: ItemIds.solved),
    ],
  );
}

/// Сон ночи, закончившейся утром [day].
class SleepForm extends ConsumerStatefulWidget {
  const SleepForm({required this.day, required this.isToday, super.key});

  final Day day;
  final bool isToday;

  @override
  ConsumerState<SleepForm> createState() => _SleepFormState();
}

class _SleepFormState extends ConsumerState<SleepForm> {
  late int _bed;
  late int _wake;

  @override
  void initState() {
    super.initState();
    final world = ref.read(worldProvider).requireValue;
    final known = world.sleeps[widget.day];
    final pending = widget.isToday ? world.settings.pendingBedAt : null;
    final now = ref.read(nowProvider)();
    int minutes(DateTime t) => t.hour * 60 + t.minute;
    _bed = minutes(known?.bedAt ?? pending ?? DateTime(2026));
    _wake = known != null
        ? minutes(known.wakeAt)
        : pending != null
        ? minutes(now)
        : 8 * 60;
  }

  /// Отбой позже подъёма по часам — значит, лёг накануне.
  DateTime get _bedAt =>
      _bed < _wake ? widget.day.at(_bed) : widget.day.previous.at(_bed);
  DateTime get _wakeAt => widget.day.at(_wake);

  Future<void> _save() async {
    await ref
        .read(questRepositoryProvider)
        .logSleep(bedAt: _bedAt, wakeAt: _wakeAt);
    if (widget.isToday) {
      await ref
          .read(settingsRepositoryProvider)
          .update((s) => s.copyWith(pendingBedAt: () => null));
    }
    unawaited(HapticFeedback.mediumImpact());
    if (mounted) Navigator.pop(context);
  }

  Future<void> _goToBed() async {
    final now = ref.read(nowProvider)();
    await ref
        .read(settingsRepositoryProvider)
        .update((s) => s.copyWith(pendingBedAt: () => now));
    if (!mounted) return;
    Navigator.pop(context);
    showMessage(context, 'Отбой в ${formatTime(now)}. Утром отметь подъём.');
  }

  @override
  Widget build(BuildContext context) {
    final world = ref.watch(worldProvider).requireValue;
    final duration = _wakeAt.difference(_bedAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ночь на ${formatDayShort(widget.day)}, сон засчитывается в день '
          'пробуждения.',
          style: SystemText.small,
        ),
        const SizedBox(height: 8),
        TimeRow(
          title: 'Отбой',
          minutes: _bed,
          onChanged: (value) => setState(() => _bed = value),
        ),
        const Divider(),
        TimeRow(
          title: 'Подъём',
          minutes: _wake,
          onChanged: (value) => setState(() => _wake = value),
        ),
        const SizedBox(height: 12),
        Text(formatDuration(duration), style: SystemText.title),
        const SizedBox(height: 20),
        SystemButton(
          label: 'Записать сон',
          onPressed: duration.inMinutes > 0 ? _save : null,
        ),
        if (widget.isToday) ...[
          const SizedBox(height: 8),
          SystemButton(
            label: 'Ложусь спать сейчас',
            kind: SystemButtonKind.quiet,
            onPressed: _goToBed,
          ),
        ],
        if (world.sleeps.containsKey(widget.day))
          SystemRow(
            title: 'Удалить запись о сне',
            color: SystemColors.penaltyText,
            trailing: const SizedBox.shrink(),
            onTap: () async {
              final quests = ref.read(questRepositoryProvider);
              Navigator.pop(context);
              await quests.deleteSleep(widget.day);
            },
          ),
      ],
    );
  }
}
