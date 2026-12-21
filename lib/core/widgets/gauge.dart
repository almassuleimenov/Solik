import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/theme/system_theme.dart';

/// Рейка: водомерная шкала с делениями и отметкой нормы.
///
/// Вся ширина — [span] норм, поэтому сделанное сверх нормы видно справа от
/// отметки. Это главный образ приложения: норма и бонус одним взглядом.
class Gauge extends StatelessWidget {
  const Gauge({
    required this.ratio,
    required this.label,
    this.span = 4 / 3,
    this.height = 14,
    this.divisions = 40,
    this.color = SystemColors.water,
    this.dimmed = false,
    super.key,
  });

  /// Доля от нормы: 1 — ровно норма.
  final double ratio;

  /// Описание для VoiceOver.
  final String label;
  final double span;
  final double height;
  final int divisions;
  final Color color;
  final bool dimmed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    value: '${(ratio * 100).round()}%',
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: math.min(ratio, span)),
        duration: SystemMotion.of(context, SystemMotion.moveTime),
        curve: SystemMotion.move,
        builder: (context, value, _) => CustomPaint(
          size: Size(double.infinity, height),
          painter: _GaugePainter(
            value: value,
            span: span,
            divisions: divisions,
            color: dimmed ? color.withValues(alpha: 0.45) : color,
          ),
        ),
      ),
    ),
  );
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.value,
    required this.span,
    required this.divisions,
    required this.color,
  });

  final double value;
  final double span;
  final int divisions;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final barTop = size.height * 0.45;
    final bar = Rect.fromLTRB(0, barTop, size.width, size.height);
    canvas.drawRect(bar, Paint()..color = SystemColors.slate);

    final level = size.width * (value / span).clamp(0.0, 1.0);
    if (level > 0) {
      canvas
        ..drawRect(
          Rect.fromLTRB(0, barTop, level, size.height),
          Paint()..color = color,
        )
        // Кромка воды: по ней читается точное значение.
        ..drawRect(
          Rect.fromLTRB(math.max(0, level - 2), barTop, level, size.height),
          Paint()..color = SystemColors.system,
        );
    }

    final tick = Paint()
      ..color = SystemColors.lineStrong
      ..strokeWidth = 1;
    for (var i = 0; i <= divisions; i++) {
      final x = (size.width - 1) * i / divisions + 0.5;
      final isMajor = i % 10 == 0;
      canvas.drawLine(
        Offset(x, isMajor ? 0 : barTop * 0.5),
        Offset(x, barTop - 1),
        tick,
      );
    }

    if (span > 1) {
      final x = size.width / span;
      canvas.drawRect(
        Rect.fromLTRB(x - 1, 0, x + 1, size.height),
        Paint()..color = SystemColors.system,
      );
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.color != color || old.span != span;
}
