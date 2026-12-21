import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/theme/system_theme.dart';
import 'package:sistema/core/widgets/system_widgets.dart';

enum WindowTone { neutral, victory, penalty }

/// Окно Системы: раскрывается из горизонтальной линии. Единственная заметная
/// анимация в приложении, поэтому используется только для событий и решений.
Future<bool> showSystemWindow(
  BuildContext context, {
  required String title,
  required String body,
  String confirm = 'Принять',
  String? cancel,
  WindowTone tone = WindowTone.neutral,
}) async {
  final result = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: cancel != null,
    barrierLabel: 'Закрыть',
    barrierColor: SystemColors.background.withValues(alpha: 0.8),
    transitionDuration: SystemMotion.of(context, SystemMotion.unfoldTime),
    pageBuilder: (context, _, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(pagePadding),
        child: _WindowBody(
          title: title,
          body: body,
          confirm: confirm,
          cancel: cancel,
          tone: tone,
        ),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: SystemMotion.unfold,
        reverseCurve: Curves.easeOut,
      );
      return AnimatedBuilder(
        animation: curved,
        builder: (context, child) =>
            ClipRect(clipper: _UnfoldClipper(curved.value), child: child),
        child: child,
      );
    },
  );
  return result ?? false;
}

class _UnfoldClipper extends CustomClipper<Rect> {
  const _UnfoldClipper(this.value);

  final double value;

  @override
  Rect getClip(Size size) => Rect.fromCenter(
    center: size.center(Offset.zero),
    width: size.width,
    height: size.height * value,
  );

  @override
  bool shouldReclip(_UnfoldClipper old) => old.value != value;
}

class _WindowBody extends StatelessWidget {
  const _WindowBody({
    required this.title,
    required this.body,
    required this.confirm,
    required this.cancel,
    required this.tone,
  });

  final String title;
  final String body;
  final String confirm;
  final String? cancel;
  final WindowTone tone;

  @override
  Widget build(BuildContext context) {
    final edge = switch (tone) {
      WindowTone.neutral => SystemColors.system,
      WindowTone.victory => SystemColors.system,
      WindowTone.penalty => SystemColors.penalty,
    };
    return Material(
      type: MaterialType.transparency,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        decoration: BoxDecoration(
          color: SystemColors.surface,
          border: Border.all(color: edge),
          boxShadow: [
            if (tone == WindowTone.victory)
              const BoxShadow(color: SystemColors.aura, blurRadius: 30),
          ],
        ),
        padding: const EdgeInsets.all(8),
        child: Brackets(
          color: edge,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '[Система]',
                  style: SystemText.data.copyWith(
                    color: tone == WindowTone.penalty
                        ? SystemColors.penaltyText
                        : SystemColors.system,
                  ),
                ),
                const SizedBox(height: 8),
                Text(title, style: SystemText.title),
                const SizedBox(height: 12),
                Text(body, style: SystemText.body),
                const SizedBox(height: 24),
                SystemButton(
                  label: confirm,
                  kind: tone == WindowTone.penalty
                      ? SystemButtonKind.danger
                      : SystemButtonKind.primary,
                  onPressed: () => Navigator.pop(context, true),
                ),
                if (cancel != null) ...[
                  const SizedBox(height: 8),
                  SystemButton(
                    label: cancel!,
                    kind: SystemButtonKind.quiet,
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
