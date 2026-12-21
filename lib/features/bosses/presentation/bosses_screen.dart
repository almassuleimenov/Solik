import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/widgets/pickers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/core/widgets/system_window.dart';
import 'package:sistema/features/bosses/domain/boss_metric.dart';
import 'package:sistema/features/bosses/presentation/boss_card.dart';
import 'package:sistema/features/game/domain/world.dart';

class BossesScreen extends ConsumerWidget {
  const BossesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => WorldBuilder(
    builder: (context, world) {
      final all = [for (final b in world.bosses) BossProgress.of(b, world)];
      final active = all.where((b) => b.status == BossStatus.active).toList()
        ..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
      final past = all.where((b) => b.status != BossStatus.active).toList()
        ..sort((a, b) => b.boss.deadline.compareTo(a.boss.deadline));
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              pagePadding,
              16,
              pagePadding,
              40,
            ),
            children: [
              Text('Боссы', style: SystemText.display),
              const SizedBox(height: 8),
              Text(
                active.isEmpty
                    ? 'Босс — большая цель на месяц, квартал или год. '
                          'Победа даёт XP и титул.'
                    : 'Сначала те, у кого меньше времени.',
                style: SystemText.small,
              ),
              const SizedBox(height: 20),
              for (final boss in active)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: BossCard(
                    progress: boss,
                    onTap: () => _openActions(context, ref, boss),
                  ),
                ),
              SystemButton(
                label: 'Вызвать босса',
                onPressed: () => showSystemSheet<void>(
                  context,
                  title: 'Новый босс',
                  builder: (_) => _BossForm(world: world),
                ),
              ),
              if (past.isNotEmpty) const SectionTitle('Прошлые'),
              for (final boss in past)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: BossCard(
                    progress: boss,
                    onTap: () => _openActions(context, ref, boss),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _openActions(
    BuildContext context,
    WidgetRef ref,
    BossProgress progress,
  ) => showSystemSheet<void>(
    context,
    title: progress.boss.title,
    builder: (_) => _BossActions(progress: progress),
  );
}

class _BossActions extends ConsumerStatefulWidget {
  const _BossActions({required this.progress});

  final BossProgress progress;

  @override
  ConsumerState<_BossActions> createState() => _BossActionsState();
}

class _BossActionsState extends ConsumerState<_BossActions> {
  late final _value = TextEditingController(
    text: formatNumber(widget.progress.value),
  );
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final boss = widget.progress.boss;
    final defeated = widget.progress.status == BossStatus.defeated;
    final repository = ref.read(bossRepositoryProvider);
    final agreed = await showSystemWindow(
      context,
      title: 'Удалить босса?',
      body: defeated
          ? '«${boss.title}» исчезнет, а его ${boss.rewardXp} XP '
                'будут списаны.'
          : '«${boss.title}» исчезнет вместе с прогрессом.',
      confirm: 'Удалить босса',
      cancel: 'Оставить',
      tone: WindowTone.penalty,
    );
    if (!agreed) return;
    await repository.delete(boss.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _save() async {
    final value = parseNumber(_value.text);
    if (value == null) {
      setState(() => _error = 'Введи число');
      return;
    }
    await ref
        .read(bossRepositoryProvider)
        .setManualValue(widget.progress.boss.id, value);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final metric = BossMetric.byId(widget.progress.boss.metric);
    final editable =
        metric == BossMetric.manual &&
        widget.progress.status == BossStatus.active;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BossCard(progress: widget.progress),
        const SizedBox(height: 20),
        if (editable) ...[
          TextField(
            controller: _value,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Текущее значение',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          SystemButton(label: 'Обновить прогресс', onPressed: _save),
          const SizedBox(height: 8),
        ] else if (metric != BossMetric.manual)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Прогресс считается сам: ${metric.label.toLowerCase()}.',
              style: SystemText.small,
            ),
          ),
        SystemButton(
          label: 'Удалить босса',
          kind: SystemButtonKind.danger,
          onPressed: _delete,
        ),
      ],
    );
  }
}

class _BossForm extends ConsumerStatefulWidget {
  const _BossForm({required this.world});

  final World world;

  @override
  ConsumerState<_BossForm> createState() => _BossFormState();
}

class _BossFormState extends ConsumerState<_BossForm> {
  final _title = TextEditingController();
  final _target = TextEditingController();
  final _start = TextEditingController();
  final _unit = TextEditingController();
  final _rewardTitle = TextEditingController();
  late final _reward = TextEditingController(
    text: '${BossPeriod.month.defaultReward}',
  );
  var _metric = BossMetric.manual;
  var _period = BossPeriod.month;
  late Day _deadline = _period.deadlineFrom(widget.world.today);
  String? _titleError;
  String? _targetError;

  @override
  void dispose() {
    for (final controller in [
      _title,
      _target,
      _start,
      _unit,
      _rewardTitle,
      _reward,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final world = widget.world;
    final target = parseNumber(_target.text);
    final start = switch (_metric) {
      BossMetric.manual => parseNumber(_start.text) ?? 0,
      BossMetric.cfRating => (world.settings.cfRating ?? 0).toDouble(),
      BossMetric.level => world.game.level.toDouble(),
      _ => 0.0,
    };
    setState(() {
      _titleError = _title.text.trim().isEmpty ? 'Назови цель' : null;
      _targetError = target == null
          ? 'Введи число'
          : target <= start
          ? 'Цель должна быть больше ${formatNumber(start)}'
          : null;
    });
    if (_titleError != null || _targetError != null || target == null) return;
    await ref
        .read(bossRepositoryProvider)
        .create(
          title: _title.text.trim(),
          metric: _metric,
          unit: _metric == BossMetric.manual ? _unit.text.trim() : _metric.unit,
          startValue: start,
          targetValue: target,
          period: _period,
          startDate: _metric.isAccumulated
              ? _periodStart(world.today)
              : world.today,
          deadline: _deadline,
          rewardXp: int.tryParse(_reward.text.trim()) ?? _period.defaultReward,
          rewardTitle: _rewardTitle.text.trim(),
        );
    if (mounted) Navigator.pop(context);
  }

  /// «Доход за месяц» считает и то, что заработано до создания цели.
  Day _periodStart(Day today) {
    final month = ((today.month - 1) ~/ _period.months) * _period.months + 1;
    return Day(today.year, month, 1);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: 'Цель',
          hintText: 'IELTS 7.0',
          errorText: _titleError,
        ),
      ),
      const SizedBox(height: 16),
      Text('Откуда брать прогресс', style: SystemText.small),
      const SizedBox(height: 8),
      ChoiceRow<BossMetric>(
        values: BossMetric.values,
        selected: _metric,
        label: (metric) => metric.label,
        onSelected: (metric) => setState(() => _metric = metric),
      ),
      if (_metric == BossMetric.cfRating &&
          widget.world.settings.cfHandle.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Укажи хэндл Codeforces в настройках, иначе рейтинг не обновится.',
            style: SystemText.small.copyWith(color: SystemColors.penaltyText),
          ),
        ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: _metric.unit.isEmpty
                    ? 'Победа при'
                    : 'Победа при, ${_metric.unit}',
                errorText: _targetError,
                errorMaxLines: 2,
              ),
            ),
          ),
          if (_metric == BossMetric.manual) ...[
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _start,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Сейчас'),
              ),
            ),
          ],
        ],
      ),
      if (_metric == BossMetric.manual) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _unit,
          decoration: const InputDecoration(
            labelText: 'Единица',
            hintText: 'балл, страниц',
          ),
        ),
      ],
      const SizedBox(height: 16),
      ChoiceRow<BossPeriod>(
        values: BossPeriod.values,
        selected: _period,
        label: (period) => period.label,
        onSelected: (period) => setState(() {
          _period = period;
          _deadline = period.deadlineFrom(widget.world.today);
          _reward.text = '${period.defaultReward}';
        }),
      ),
      const SizedBox(height: 4),
      DateRow(
        title: 'Дедлайн',
        day: _deadline,
        first: widget.world.today,
        onChanged: (day) => setState(() => _deadline = day),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _reward,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Награда, XP'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _rewardTitle,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Титул'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 24),
      SystemButton(label: 'Вызвать босса', onPressed: _save),
    ],
  );
}
