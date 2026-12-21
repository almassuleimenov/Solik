import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sistema/app/app.dart';
import 'package:sistema/core/config/build_flags.dart';
import 'package:sistema/core/format.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/widgets/pickers.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/backup/presentation/backup_screen.dart';
import 'package:sistema/features/codeforces/data/codeforces_sync.dart';
import 'package:sistema/features/game/domain/quest_category.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/health/data/health_sync.dart';
import 'package:sistema/features/profile/presentation/player_screen.dart';
import 'package:sistema/features/settings/domain/app_settings.dart';
import 'package:sistema/features/settings/presentation/category_screen.dart';
import 'package:sistema/features/settings/presentation/edit_value.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => WorldBuilder(
    builder: (context, world) {
      final settings = world.settings;
      final repository = ref.read(settingsRepositoryProvider);
      Future<void> update(AppSettings Function(AppSettings) change) =>
          repository.update(change);

      Future<void> editRate(
        String title,
        double current,
        AppSettings Function(AppSettings, double) apply,
      ) async {
        final value = await editNumber(
          context,
          title: title,
          label: 'Тенге за единицу',
          initial: current,
        );
        if (value != null && value > 0) await update((s) => apply(s, value));
      }

      Future<void> editGoal(
        String title,
        double currentKzt,
        AppSettings Function(AppSettings, double) apply,
      ) async {
        final rate = settings.rateToKzt(settings.currency);
        final value = await editNumber(
          context,
          title: title,
          label: 'Сумма, ${settings.currency}',
          initial: currentKzt / rate,
          allowZero: true,
        );
        if (value != null) await update((s) => apply(s, value * rate));
      }

      return Scaffold(
        appBar: AppBar(title: const Text('Настройки')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 40),
          children: [
            const SectionTitle('Игрок'),
            SystemRow(
              title: 'Имя',
              value: settings.nickname,
              onTap: () async {
                final name = await editText(
                  context,
                  title: 'Имя Игрока',
                  label: 'Имя или ник',
                  initial: settings.nickname,
                );
                if (name != null && name.isNotEmpty) {
                  await update((s) => s.copyWith(nickname: name));
                }
              },
            ),
            _AvatarRow(world: world),
            const SectionTitle('Квесты'),
            for (final category in QuestCategory.values)
              SystemRow(
                title: category.label,
                subtitle:
                    world.categories
                        .firstWhere((c) => c.id == category.id)
                        .enabled
                    ? null
                    : 'Выключена',
                value: category.code,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => CategoryScreen(category: category),
                  ),
                ),
              ),
            const SectionTitle('Время'),
            TimeRow(
              title: 'Конец дня',
              subtitle: 'Сделанное до этого часа засчитывается вчерашнему дню',
              minutes: settings.dayEndMinutes,
              onChanged: (value) {
                // Позже полудня «конец дня» съел бы следующий день.
                if (value > 12 * 60) {
                  showMessage(context, 'Конец дня должен быть до 12:00.');
                  return;
                }
                unawaited(update((s) => s.copyWith(dayEndMinutes: value)));
              },
            ),
            SystemRow(
              title: 'Дней отдыха в неделю',
              value: '${settings.restDaysPerWeek}',
              onTap: () async {
                final value = await editNumber(
                  context,
                  title: 'Дней отдыха в неделю',
                  label: 'От 0 до 6',
                  initial: settings.restDaysPerWeek.toDouble(),
                  allowZero: true,
                );
                if (value != null) {
                  await update(
                    (s) =>
                        s.copyWith(restDaysPerWeek: value.round().clamp(0, 6)),
                  );
                }
              },
            ),
            const SectionTitle('Уведомления'),
            _SwitchRow(
              title: 'Сообщения Системы',
              value: settings.notificationsEnabled,
              onChanged: (value) async {
                if (value) {
                  final allowed = await ref
                      .read(notificationServiceProvider)
                      .requestPermission();
                  if (!allowed && context.mounted) {
                    showMessage(
                      context,
                      'iOS не разрешает уведомления. Включи их: '
                      'Настройки, Система, Уведомления.',
                    );
                  }
                }
                await update((s) => s.copyWith(notificationsEnabled: value));
              },
            ),
            if (settings.notificationsEnabled) ...[
              TimeRow(
                title: 'Утро: список квестов',
                minutes: settings.morningMinutes,
                onChanged: (v) => update((s) => s.copyWith(morningMinutes: v)),
              ),
              TimeRow(
                title: 'Вечер: что не закрыто',
                minutes: settings.eveningMinutes,
                onChanged: (v) => update((s) => s.copyWith(eveningMinutes: v)),
              ),
              TimeRow(
                title: 'Воскресенье: итоги недели',
                minutes: settings.weeklyMinutes,
                onChanged: (v) => update((s) => s.copyWith(weeklyMinutes: v)),
              ),
              Text(
                'Ещё Система предупредит за час до конца дня и за 30 минут '
                'до отбоя. Время отбоя меняется в категории «Сон».',
                style: SystemText.small,
              ),
            ],
            const SectionTitle('Автоматическая проверка'),
            _CodeforcesRows(world: world),
            _HealthRow(world: world),
            const SectionTitle('Деньги'),
            Text('Валюта по умолчанию', style: SystemText.small),
            const SizedBox(height: 8),
            ChoiceRow<String>(
              values: AppSettings.currencies,
              selected: settings.currency,
              label: (value) => value,
              onSelected: (value) => update((s) => s.copyWith(currency: value)),
            ),
            const SizedBox(height: 8),
            SystemRow(
              title: 'Цель на месяц',
              value: _goal(world, settings.monthIncomeGoalKzt),
              onTap: () => editGoal(
                'Цель на месяц',
                settings.monthIncomeGoalKzt,
                (s, v) => s.copyWith(monthIncomeGoalKzt: v),
              ),
            ),
            SystemRow(
              title: 'Цель на год',
              value: _goal(world, settings.yearIncomeGoalKzt),
              onTap: () => editGoal(
                'Цель на год',
                settings.yearIncomeGoalKzt,
                (s, v) => s.copyWith(yearIncomeGoalKzt: v),
              ),
            ),
            SystemRow(
              title: 'Курс USD',
              subtitle: 'Для новых записей',
              value: '${settings.usdRate} ₸',
              onTap: () => editRate(
                'Курс USD',
                settings.usdRate,
                (s, v) => s.copyWith(usdRate: v),
              ),
            ),
            SystemRow(
              title: 'Курс KRW',
              subtitle: 'Для новых записей',
              value: '${settings.krwRate} ₸',
              onTap: () => editRate(
                'Курс KRW',
                settings.krwRate,
                (s, v) => s.copyWith(krwRate: v),
              ),
            ),
            const SectionTitle('Данные'),
            SystemRow(
              title: 'Копии и сброс',
              subtitle: 'Экспорт, импорт, автоматические копии',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const BackupScreen()),
              ),
            ),
            const SizedBox(height: 24),
            const _Version(),
          ],
        ),
      );
    },
  );

  static String _goal(World world, double kzt) =>
      kzt > 0 ? formatMoneyGoal(world, kzt) : 'не задана';
}

String formatMoneyGoal(World world, double kzt) => formatMoney(
  kzt / world.settings.rateToKzt(world.settings.currency),
  world.settings.currency,
);

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: SystemRow(
      title: title,
      subtitle: subtitle,
      trailing: Switch(value: value, onChanged: onChanged),
    ),
  );
}

class _AvatarRow extends ConsumerWidget {
  const _AvatarRow({required this.world});

  final World world;

  Future<void> _pick(WidgetRef ref) async {
    final repository = ref.read(settingsRepositoryProvider);
    // Маленький размер: аватар лежит в базе и попадает в резервные копии.
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 384,
      maxHeight: 384,
      imageQuality: 80,
      requestFullMetadata: false,
    );
    if (image == null) return;
    final encoded = base64Encode(await image.readAsBytes());
    await repository.update((s) => s.copyWith(avatarBase64: () => encoded));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    children: [
      SystemRow(
        title: 'Аватар',
        trailing: PlayerAvatar(world: world, size: 40),
        onTap: () => _pick(ref),
      ),
      if (world.settings.avatarBase64 != null)
        SystemRow(
          title: 'Убрать аватар',
          color: SystemColors.muted,
          trailing: const SizedBox.shrink(),
          onTap: () => ref
              .read(settingsRepositoryProvider)
              .update((s) => s.copyWith(avatarBase64: () => null)),
        ),
    ],
  );
}

class _CodeforcesRows extends ConsumerStatefulWidget {
  const _CodeforcesRows({required this.world});

  final World world;

  @override
  ConsumerState<_CodeforcesRows> createState() => _CodeforcesRowsState();
}

class _CodeforcesRowsState extends ConsumerState<_CodeforcesRows> {
  var _busy = false;

  Future<void> _sync() async {
    if (_busy) return;
    setState(() => _busy = true);
    var message = '';
    try {
      final result = await ref
          .read(codeforcesSyncProvider)
          .sync(widget.world.firstDay);
      message = result == null
          ? 'Сначала укажи хэндл.'
          : 'Новых задач: ${result.added}. '
                'Рейтинг: ${result.rating ?? 'пока нет'}.';
    } on CodeforcesException catch (error) {
      message = error.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final settings = widget.world.settings;
    final synced = settings.cfSyncedAt;
    return Column(
      children: [
        SystemRow(
          title: 'Хэндл Codeforces',
          subtitle: settings.cfRating == null
              ? null
              : 'Рейтинг ${settings.cfRating}',
          value: settings.cfHandle.isEmpty ? 'не указан' : settings.cfHandle,
          onTap: () async {
            final handle = await editText(
              context,
              title: 'Codeforces',
              label: 'Хэндл',
              initial: settings.cfHandle,
            );
            if (handle == null || handle == settings.cfHandle) return;
            await ref
                .read(settingsRepositoryProvider)
                .update(
                  (s) => s.copyWith(
                    cfHandle: handle,
                    cfRating: () => null,
                    cfSyncedAt: () => null,
                  ),
                );
            if (handle.isNotEmpty) await _sync();
          },
        ),
        if (settings.cfHandle.isNotEmpty)
          SystemRow(
            title: _busy ? 'Проверяю решения…' : 'Проверить сейчас',
            subtitle: synced == null
                ? 'Ещё не синхронизировано'
                : 'Последний раз в ${formatTime(synced)}',
            trailing: const Icon(Icons.sync, size: 20),
            onTap: _busy ? null : _sync,
          ),
      ],
    );
  }
}

class _HealthRow extends ConsumerWidget {
  const _HealthRow({required this.world});

  final World world;

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final settings = ref.read(settingsRepositoryProvider);
    final health = ref.read(healthSyncProvider);
    if (!on) {
      await settings.update((s) => s.copyWith(healthEnabled: false));
      return;
    }
    if (!await health.requestAccess()) {
      if (!context.mounted) return;
      showMessage(
        context,
        'Apple Health недоступен при этой подписи. Записывай вручную.',
      );
      return;
    }
    await settings.update((s) => s.copyWith(healthEnabled: true));
    final status = await health.sync(world.firstDay);
    if (status == HealthStatus.unavailable && context.mounted) {
      showMessage(context, 'Health не отдал данные. Проверь доступ в iOS.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => _SwitchRow(
    title: 'Apple Health',
    subtitle: BuildFlags.health
        ? 'Тренировки, шаги, бег и сон'
        : 'Выключен в этой сборке',
    value: BuildFlags.health && world.settings.healthEnabled,
    onChanged: BuildFlags.health ? (v) => _toggle(context, ref, v) : null,
  );
}

class _Version extends StatefulWidget {
  const _Version();

  @override
  State<_Version> createState() => _VersionState();
}

class _VersionState extends State<_Version> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _info,
    builder: (context, snapshot) => Row(
      children: [
        Expanded(
          child: Text(
            snapshot.hasData
                ? 'Версия ${snapshot.data!.version}, '
                      'сборка ${snapshot.data!.buildNumber}'
                : '',
            style: SystemText.dataMuted,
          ),
        ),
        TextButton(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'Система'),
          child: const Text('Лицензии'),
        ),
      ],
    ),
  );
}
