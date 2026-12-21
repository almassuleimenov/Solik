import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/database/app_database.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/domain/period_stats.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';

/// Три вопроса с автоматической сводкой над ними.
class ReflectionScreen extends StatelessWidget {
  const ReflectionScreen._({
    required this.periodKey,
    required this.title,
    required this.days,
    required this.previousDays,
    required this.previousLabel,
    required this.nextLabel,
  });

  factory ReflectionScreen.week(IsoWeek week) => ReflectionScreen._(
    periodKey: week.key,
    title: 'Итоги недели ${week.number}',
    days: week.days,
    previousDays: week.previous.days,
    previousLabel: 'прошлой неделей',
    nextLabel: 'на следующей неделе',
  );

  factory ReflectionScreen.month(YearMonth month) => ReflectionScreen._(
    periodKey: month.key,
    title: 'Итоги: ${formatMonth(month)}',
    days: month.days,
    previousDays: month.previous.days,
    previousLabel: 'прошлым месяцем',
    nextLabel: 'в следующем месяце',
  );

  final String periodKey;
  final String title;
  final List<Day> days;
  final List<Day> previousDays;
  final String previousLabel;
  final String nextLabel;

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
        children: [
          StatsBlock(world: world, stats: PeriodStats.of(world, days)),
          _Comparison(
            world: world,
            current: days,
            previous: previousDays,
            label: previousLabel,
          ),
          _ReflectionForm(
            periodKey: periodKey,
            nextLabel: nextLabel,
            initial: world.reflections[periodKey],
          ),
        ],
      ),
    ),
  );
}

class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.world,
    required this.current,
    required this.previous,
    required this.label,
  });

  final World world;
  final List<Day> current;
  final List<Day> previous;
  final String label;

  @override
  Widget build(BuildContext context) {
    final now = PeriodStats.of(world, current);
    final before = PeriodStats.of(world, previous);
    if (before.days.isEmpty) return const SizedBox.shrink();
    String signed(num delta, String Function(num) format) =>
        '${delta > 0
            ? '+'
            : delta < 0
            ? '−'
            : ''}${format(delta.abs())}';
    final rows = [
      ('XP', signed(now.xp - before.xp, formatNumber)),
      ('Закрытые дни', signed(now.completed - before.completed, formatNumber)),
      if (now.incomeKzt > 0 || before.incomeKzt > 0)
        (
          'Доход',
          signed(
            now.incomeKzt - before.incomeKzt,
            (v) => formatInDefaultCurrency(world, v.toDouble()),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('В сравнении с $label'),
        for (final (name, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(child: Text(name, style: SystemText.body)),
                Text(value, style: SystemText.data),
              ],
            ),
          ),
      ],
    );
  }
}

class _ReflectionForm extends ConsumerStatefulWidget {
  const _ReflectionForm({
    required this.periodKey,
    required this.nextLabel,
    required this.initial,
  });

  final String periodKey;
  final String nextLabel;
  final ReflectionRow? initial;

  @override
  ConsumerState<_ReflectionForm> createState() => _ReflectionFormState();
}

class _ReflectionFormState extends ConsumerState<_ReflectionForm> {
  late final _well = TextEditingController(text: widget.initial?.wentWell);
  late final _wrong = TextEditingController(text: widget.initial?.wentWrong);
  late final _change = TextEditingController(text: widget.initial?.change);

  @override
  void dispose() {
    _well.dispose();
    _wrong.dispose();
    _change.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if ([_well, _wrong, _change].every((c) => c.text.trim().isEmpty)) {
      showMessage(context, 'Ответь хотя бы на один вопрос.');
      return;
    }
    await ref
        .read(reflectionRepositoryProvider)
        .save(
          period: widget.periodKey,
          wentWell: _well.text,
          wentWrong: _wrong.text,
          change: _change.text,
        );
    unawaited(HapticFeedback.mediumImpact());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (question, controller) in [
        ('Что получилось?', _well),
        ('Что не получилось и почему?', _wrong),
        ('Что я меняю ${widget.nextLabel}?', _change),
      ]) ...[
        SectionTitle(question),
        Semantics(
          label: question,
          child: TextField(
            controller: controller,
            minLines: 3,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
      ],
      const SizedBox(height: 24),
      SystemButton(label: 'Сохранить итоги', onPressed: _save),
    ],
  );
}

/// Сохранённые ответы в экранах недели и месяца.
class ReflectionPreview extends StatelessWidget {
  const ReflectionPreview({
    required this.reflection,
    required this.onOpen,
    super.key,
  });

  final ReflectionRow? reflection;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final saved = reflection;
    if (saved == null) {
      return SystemRow(title: 'Подвести итоги', onTap: onOpen);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, text) in [
          ('Получилось', saved.wentWell),
          ('Не получилось', saved.wentWrong),
          ('Меняю', saved.change),
        ])
          if (text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: SystemText.small),
                  Text(text, style: SystemText.body),
                ],
              ),
            ),
        SystemRow(title: 'Изменить', onTap: onOpen),
      ],
    );
  }
}
