import 'dart:async';

import 'package:collection/collection.dart';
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
import 'package:sistema/core/widgets/gauge.dart';
import 'package:sistema/core/widgets/pickers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/presentation/day_cells.dart';
import 'package:sistema/features/settings/domain/app_settings.dart';

class IncomeScreen extends ConsumerWidget {
  const IncomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => WorldBuilder(
    builder: (context, world) {
      final month = YearMonth.of(world.today);
      final year = world.today.year;
      final settings = world.settings;
      final incomes = world.incomes
          .sorted((a, b) => b.id.compareTo(a.id))
          .sorted((a, b) => b.date.compareTo(a.date));
      return Scaffold(
        appBar: AppBar(title: const Text('Доход')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 40),
          children: [
            _Goal(
              world: world,
              title: formatMonth(month),
              value: world.incomeKzt(from: month.first, to: month.last),
              goal: settings.monthIncomeGoalKzt,
            ),
            const SizedBox(height: 24),
            _Goal(
              world: world,
              title: '$year год',
              value: world.incomeKzt(
                from: Day(year, 1, 1),
                to: Day(year, 12, 31),
              ),
              goal: settings.yearIncomeGoalKzt,
            ),
            const SizedBox(height: 24),
            SystemButton(
              label: 'Записать доход',
              onPressed: () => showSystemSheet<void>(
                context,
                title: 'Доход',
                builder: (_) => _IncomeForm(world: world),
              ),
            ),
            if (incomes.isNotEmpty) const SectionTitle('Записи'),
            for (final income in incomes)
              SystemRow(
                title: formatMoney(income.amountMinor / 100, income.currency),
                subtitle: [
                  formatDayShort(Day.parse(income.date)),
                  if (income.client.isNotEmpty) income.client,
                  if (income.note.isNotEmpty) income.note,
                ].join(', '),
                trailing: IconButton(
                  tooltip: 'Удалить запись',
                  onPressed: () => _delete(context, ref, income),
                  icon: Icon(Icons.close, size: 20, color: SystemColors.muted),
                ),
              ),
          ],
        ),
      );
    },
  );

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    IncomeRow income,
  ) async {
    final quests = ref.read(questRepositoryProvider);
    await quests.deleteIncome(income.id);
    if (!context.mounted) return;
    showMessage(
      context,
      'Доход удалён',
      action: SnackBarAction(
        label: 'Вернуть',
        onPressed: () => quests.restoreIncome(income),
      ),
    );
  }
}

class _Goal extends StatelessWidget {
  const _Goal({
    required this.world,
    required this.title,
    required this.value,
    required this.goal,
  });

  final World world;
  final String title;
  final double value;
  final double goal;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: SystemText.small),
      Text(formatInDefaultCurrency(world, value), style: SystemText.title),
      const SizedBox(height: 8),
      if (goal > 0) ...[
        Gauge(ratio: value / goal, height: 20, label: 'Цель: $title'),
        const SizedBox(height: 4),
        Text(
          'Цель ${formatInDefaultCurrency(world, goal)}',
          style: SystemText.dataMuted,
        ),
      ] else
        Text('Цель задаётся в настройках', style: SystemText.small),
    ],
  );
}

class _IncomeForm extends ConsumerStatefulWidget {
  const _IncomeForm({required this.world});

  final World world;

  @override
  ConsumerState<_IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends ConsumerState<_IncomeForm> {
  final _amount = TextEditingController();
  final _client = TextEditingController();
  final _note = TextEditingController();
  late String _currency = widget.world.settings.currency;
  late Day _day = widget.world.today;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _client.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parseNumber(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Введи сумму больше нуля');
      return;
    }
    await ref
        .read(questRepositoryProvider)
        .addIncome(
          day: _day,
          amount: amount,
          currency: _currency,
          rateToKzt: widget.world.settings.rateToKzt(_currency),
          client: _client.text,
          note: _note.text,
        );
    unawaited(HapticFeedback.mediumImpact());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _amount,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: SystemText.title,
        decoration: InputDecoration(labelText: 'Сумма', errorText: _error),
      ),
      const SizedBox(height: 12),
      ChoiceRow<String>(
        values: AppSettings.currencies,
        selected: _currency,
        label: (value) => value,
        onSelected: (value) => setState(() => _currency = value),
      ),
      if (_currency != 'KZT')
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Курс ${widget.world.settings.rateToKzt(_currency)} ₸. '
            'Меняется в настройках.',
            style: SystemText.small,
          ),
        ),
      const SizedBox(height: 16),
      TextField(
        controller: _client,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Клиент или источник'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Заметка'),
      ),
      DateRow(
        title: 'Дата',
        day: _day,
        last: widget.world.today,
        onChanged: (day) => setState(() => _day = day),
      ),
      const SizedBox(height: 16),
      SystemButton(label: 'Записать доход', onPressed: _save),
    ],
  );
}
