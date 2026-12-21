import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/time/day.dart';
import 'package:sistema/core/time/period.dart';
import 'package:sistema/core/widgets/gauge.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/core/widgets/system_window.dart';
import 'package:sistema/features/game/domain/day_models.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/quests/data/quest_repository.dart';
import 'package:sistema/features/quests/presentation/log_sheet.dart';
import 'package:sistema/features/quests/presentation/quest_list.dart';
import 'package:sistema/features/reflection/presentation/reflection_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) => WorldBuilder(
    builder: (context, world) {
      final result = world.todayResult;
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              pagePadding,
              16,
              pagePadding,
              40,
            ),
            children: [
              _LevelHeader(world: world),
              const SizedBox(height: 20),
              _DayStatus(world: world),
              ..._reflectionPrompts(context, world),
              if (result.penalty case final penalty?)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: _PenaltyCard(world: world, penalty: penalty),
                ),
              if (result.isRest)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    'Сегодня день отдыха. Стрик сохранится, XP за квесты '
                    'не начисляется.',
                    style: SystemText.body,
                  ),
                ),
              QuestList(world: world, day: world.today),
              NoteField(
                key: ValueKey(world.today),
                day: world.today,
                initial: world.days[world.today]?.note ?? '',
              ),
              const SizedBox(height: 24),
              _RestButton(world: world),
            ],
          ),
        ),
      );
    },
  );

  static List<Widget> _reflectionPrompts(BuildContext context, World world) {
    final today = world.today;
    final week = IsoWeek.of(today);
    final month = YearMonth.of(today);
    bool lived(Day last) => !last.isBefore(world.firstDay);

    final due = <(String, Widget)>[
      if (lived(week.previous.sunday) &&
          !world.reflections.containsKey(week.previous.key))
        (
          'Неделя ${week.previous.number} ждёт итогов',
          ReflectionScreen.week(week.previous),
        )
      else if (today.weekday == DateTime.sunday &&
          !world.reflections.containsKey(week.key))
        ('Подведи итоги недели', ReflectionScreen.week(week)),
      if (lived(month.previous.last) &&
          !world.reflections.containsKey(month.previous.key))
        (
          '${formatMonthName(month.previous.month)} ждёт итогов',
          ReflectionScreen.month(month.previous),
        ),
    ];
    return [
      if (due.isNotEmpty) const SizedBox(height: 16),
      for (final (title, screen) in due)
        SystemRow(
          title: title,
          color: SystemColors.system,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => screen),
          ),
        ),
    ];
  }
}

class _LevelHeader extends StatelessWidget {
  const _LevelHeader({required this.world});

  final World world;

  @override
  Widget build(BuildContext context) {
    final progress = world.game.progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Уровень ${progress.level}',
                    maxLines: 1,
                    style: SystemText.display,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            RankBadge(rank: world.game.rank.short),
          ],
        ),
        const SizedBox(height: 16),
        Gauge(
          ratio: progress.fraction,
          span: 1,
          height: 28,
          divisions: 50,
          label: 'Опыт до следующего уровня',
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                progress.xpNeeded == 0
                    ? '${formatNumber(world.game.totalXp)} XP, предел достигнут'
                    : '${formatNumber(progress.xpInto)} / '
                          '${formatNumber(progress.xpNeeded)} XP',
                style: SystemText.data,
              ),
            ),
            Text(
              '${world.todayResult.xp >= 0 ? '+' : ''}'
              '${formatNumber(world.todayResult.xp)} сегодня',
              style: SystemText.data.copyWith(color: SystemColors.system),
            ),
          ],
        ),
      ],
    );
  }
}

/// Ромб ранга. Свечение зарезервировано за рангом: больше нигде его нет.
class RankBadge extends StatelessWidget {
  const RankBadge({required this.rank, super.key});

  final String rank;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Ранг $rank',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: 60,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: 0.785398,
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: SystemColors.surface,
                border: Border.all(color: SystemColors.system),
                boxShadow: const [
                  BoxShadow(color: SystemColors.aura, blurRadius: 14),
                ],
              ),
            ),
          ),
          Text(
            rank,
            textScaler: TextScaler.noScaling,
            style: SystemText.heading.copyWith(
              fontSize: rank.length > 1 ? 16 : 22,
              height: 1,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Остаток дня и стрик. Обновляет сам себя раз в минуту.
class _DayStatus extends ConsumerStatefulWidget {
  const _DayStatus({required this.world});

  final World world;

  @override
  ConsumerState<_DayStatus> createState() => _DayStatusState();
}

class _DayStatusState extends ConsumerState<_DayStatus> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final world = widget.world;
    final result = world.todayResult;
    final now = ref.watch(nowProvider)();
    final end = world.clock.endOf(world.today);
    final left = end.difference(now);
    final status = result.isComplete
        ? 'День закрыт'
        : 'До конца дня ${formatDuration(left.isNegative ? Duration.zero : left)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(formatDayLong(world.today), style: SystemText.strong),
        const SizedBox(height: 2),
        Text(
          '$status. Стрик ${countDays(world.game.streak)}, '
          'рекорд ${world.game.bestStreak}.',
          style: SystemText.small,
        ),
      ],
    );
  }
}

class _PenaltyCard extends StatelessWidget {
  const _PenaltyCard({required this.world, required this.penalty});

  final World world;
  final PenaltyQuest penalty;

  @override
  Widget build(BuildContext context) {
    final norm = penalty.norm;
    return Brackets(
      color: penalty.isDone ? SystemColors.lineStrong : SystemColors.penalty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            penalty.isDone ? 'Штраф отработан' : 'Штрафной квест',
            style: SystemText.heading.copyWith(
              color: penalty.isDone ? null : SystemColors.penaltyText,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${norm.name}: ${formatAmount(penalty.required, norm.unit)} '
            'за сегодня. Причина: пропуск ${formatDayShort(penalty.failedDay)}',
            style: SystemText.body,
          ),
          const SizedBox(height: 12),
          Gauge(
            ratio: penalty.amount / penalty.required,
            label: 'Штрафной квест',
            color: penalty.isDone ? SystemColors.water : SystemColors.penalty,
          ),
          if (!penalty.isDone) ...[
            const SizedBox(height: 16),
            SystemButton(
              label: 'Записать',
              kind: SystemButtonKind.danger,
              onPressed: () => showLogSheet(
                context,
                world: world,
                day: world.today,
                norm: norm,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Заметка дня. Сохраняется сама после паузы в наборе и при уходе с экрана.
class NoteField extends ConsumerStatefulWidget {
  const NoteField({required this.day, required this.initial, super.key});

  final Day day;
  final String initial;

  @override
  ConsumerState<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends ConsumerState<NoteField> {
  late final _controller = TextEditingController(text: widget.initial);
  late final QuestRepository _quests = ref.read(questRepositoryProvider);
  late String _saved = widget.initial;
  Timer? _debounce;

  void _save() {
    _debounce?.cancel();
    final text = _controller.text.trim();
    if (text == _saved) return;
    _saved = text;
    unawaited(_quests.setNote(widget.day, text));
  }

  @override
  void didUpdateWidget(NoteField old) {
    super.didUpdateWidget(old);
    // Заметку могли изменить на экране дня или заменить импортом. Текст,
    // который ещё набирают, не трогаем.
    final untouched = _controller.text.trim() == _saved;
    if (widget.initial != old.initial && untouched) {
      _saved = widget.initial;
      _controller.text = widget.initial;
    }
  }

  @override
  void dispose() {
    _save();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Заметка дня'),
      TextField(
        controller: _controller,
        minLines: 2,
        maxLines: 4,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(500)],
        decoration: const InputDecoration(
          hintText: 'Что получилось сегодня, мысль дня',
        ),
        onChanged: (_) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 800), _save);
        },
        onTapOutside: (_) {
          FocusManager.instance.primaryFocus?.unfocus();
          _save();
        },
      ),
    ],
  );
}

class _RestButton extends ConsumerWidget {
  const _RestButton({required this.world});

  final World world;

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    Day day, {
    required bool rest,
  }) async {
    final limit = world.settings.restDaysPerWeek;
    if (rest) {
      final agreed = await showSystemWindow(
        context,
        title: 'Отдых: ${formatDayShort(day)}',
        body:
            'Стрик сохранится, но XP за этот день не будет. '
            'Лимит: ${countDays(limit)} в неделю.',
        confirm: 'Отдыхать',
        cancel: 'Отмена',
      );
      if (!agreed) return;
    }
    try {
      await ref
          .read(questRepositoryProvider)
          .setRest(day, rest: rest, limit: limit);
    } on RestLimitException catch (error) {
      if (!context.mounted) return;
      showMessage(
        context,
        'На этой неделе отдых уже использован: '
        'лимит ${countDays(error.limit)}.',
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tomorrow = world.today.next;
    final restToday = world.todayResult.isRest;
    final restTomorrow = world.days[tomorrow]?.isRest ?? false;
    return Column(
      children: [
        SystemRow(
          title: restToday ? 'Отменить отдых сегодня' : 'Отдыхать сегодня',
          onTap: () => _set(context, ref, world.today, rest: !restToday),
        ),
        const Divider(),
        SystemRow(
          title: restTomorrow ? 'Отменить отдых завтра' : 'Отдыхать завтра',
          onTap: () => _set(context, ref, tomorrow, rest: !restTomorrow),
        ),
      ],
    );
  }
}
