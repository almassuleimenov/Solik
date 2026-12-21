import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/app/system_host.dart';
import 'package:sistema/core/providers.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/widgets/system_widgets.dart';
import 'package:sistema/features/bosses/presentation/bosses_screen.dart';
import 'package:sistema/features/game/domain/world.dart';
import 'package:sistema/features/history/presentation/year_screen.dart';
import 'package:sistema/features/profile/presentation/player_screen.dart';
import 'package:sistema/features/quests/presentation/today_screen.dart';

class SistemaApp extends StatelessWidget {
  const SistemaApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Система',
    theme: buildSystemTheme(),
    debugShowCheckedModeBanner: false,
    locale: const Locale('ru'),
    supportedLocales: const [Locale('ru')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const SystemHost(child: HomeShell()),
  );
}

/// Ждёт первый срез данных; дальше экраны обновляются без мерцания.
class WorldBuilder extends ConsumerWidget {
  const WorldBuilder({required this.builder, super.key});

  final Widget Function(BuildContext context, World world) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(worldProvider);
    if (state.value case final world?) return builder(context, world);
    if (state.hasError) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(pagePadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Не удалось прочитать данные', style: SystemText.heading),
                const SizedBox(height: 8),
                Text('${state.error}', style: SystemText.dataMuted),
                const SizedBox(height: 16),
                SystemButton(
                  label: 'Повторить',
                  onPressed: () => ref.read(worldRepositoryProvider).refresh(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const Scaffold(body: SizedBox.expand());
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  var _index = 0;

  static const _tabs = <(String, IconData, Widget)>[
    ('Квесты', Icons.checklist, TodayScreen()),
    ('История', Icons.calendar_view_month, YearScreen()),
    ('Боссы', Icons.flag_outlined, BossesScreen()),
    ('Игрок', Icons.person_outline, PlayerScreen()),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: _index,
      children: [
        // Скрытые вкладки не анимируются и не тратят батарею.
        for (final (index, tab) in _tabs.indexed)
          TickerMode(enabled: index == _index, child: tab.$3),
      ],
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: BoxDecoration(
        color: SystemColors.background,
        border: Border(top: BorderSide(color: SystemColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final (index, tab) in _tabs.indexed)
              Expanded(
                child: _TabButton(
                  label: tab.$1,
                  icon: tab.$2,
                  selected: index == _index,
                  onTap: () {
                    if (index == _index) return;
                    unawaited(HapticFeedback.selectionClick());
                    setState(() => _index = index);
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? SystemColors.system : SystemColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(top: 9, bottom: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 24),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.3),
                style: SystemText.small.copyWith(color: color, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
