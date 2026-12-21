import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sistema/core/theme/system_theme.dart';

/// Уголки видоискателя вокруг важного блока.
class Brackets extends StatelessWidget {
  const Brackets({
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
    super.key,
  });

  final Widget child;
  final Color? color;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BracketsPainter(color ?? SystemColors.lineStrong),
    child: Padding(padding: padding, child: child),
  );
}

class _BracketsPainter extends CustomPainter {
  const _BracketsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 12.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final r = (Offset.zero & size).deflate(0.5);
    canvas.drawPath(
      Path()
        ..moveTo(r.left, r.top + arm)
        ..lineTo(r.left, r.top)
        ..lineTo(r.left + arm, r.top)
        ..moveTo(r.right - arm, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.top + arm)
        ..moveTo(r.right, r.bottom - arm)
        ..lineTo(r.right, r.bottom)
        ..lineTo(r.right - arm, r.bottom)
        ..moveTo(r.left + arm, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..lineTo(r.left, r.bottom - arm),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BracketsPainter old) => old.color != color;
}

/// Форма кнопки Системы: срезаны левый верхний и правый нижний углы.
class CutCornerBorder extends OutlinedBorder {
  const CutCornerBorder({this.cut = 12, super.side});

  final double cut;

  Path _path(Rect r) => Path()
    ..moveTo(r.left + cut, r.top)
    ..lineTo(r.right, r.top)
    ..lineTo(r.right, r.bottom - cut)
    ..lineTo(r.right - cut, r.bottom)
    ..lineTo(r.left, r.bottom)
    ..lineTo(r.left, r.top + cut)
    ..close();

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _path(rect.deflate(side.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  ShapeBorder scale(double t) =>
      CutCornerBorder(cut: cut * t, side: side.scale(t));

  @override
  CutCornerBorder copyWith({BorderSide? side}) =>
      CutCornerBorder(cut: cut, side: side ?? this.side);
}

enum SystemButtonKind { primary, quiet, danger }

class SystemButton extends StatefulWidget {
  const SystemButton({
    required this.label,
    required this.onPressed,
    this.kind = SystemButtonKind.primary,
    this.busy = false,
    super.key,
  });

  final String label;

  /// Может вернуть Future: пока он не завершён, кнопка не нажимается.
  final FutureOr<void> Function()? onPressed;
  final SystemButtonKind kind;
  final bool busy;

  @override
  State<SystemButton> createState() => _SystemButtonState();
}

class _SystemButtonState extends State<SystemButton> {
  var _pressed = false;
  var _running = false;

  bool get _enabled => widget.onPressed != null && !_running && !widget.busy;

  Future<void> _tap() async {
    if (!_enabled) return;
    unawaited(HapticFeedback.lightImpact());
    setState(() => _running = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (fill, edge, text) = switch (widget.kind) {
      SystemButtonKind.primary => (
        SystemColors.water,
        SystemColors.system,
        SystemColors.ink,
      ),
      SystemButtonKind.quiet => (
        SystemColors.surface,
        SystemColors.lineStrong,
        SystemColors.ink,
      ),
      SystemButtonKind.danger => (
        SystemColors.background,
        SystemColors.penalty,
        SystemColors.penaltyText,
      ),
    };
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      excludeSemantics: true,
      onTap: _enabled ? _tap : null,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = _enabled),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: _tap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: SystemMotion.of(context, SystemMotion.pressTime),
          curve: SystemMotion.press,
          child: AnimatedOpacity(
            opacity: widget.onPressed == null || widget.busy ? 0.45 : 1,
            duration: SystemMotion.pressTime,
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: fill,
                shape: CutCornerBorder(side: BorderSide(color: edge)),
              ),
              child: Text(
                widget.label,
                textAlign: TextAlign.center,
                style: SystemText.strong.copyWith(color: text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Выбор одного варианта из коротких подписей.
class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
    super.key,
  });

  final List<T> values;
  final T? selected;
  final String Function(T value) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in values)
        _Choice(
          label: label(value),
          selected: value == selected,
          onTap: () {
            unawaited(HapticFeedback.selectionClick());
            onSelected(value);
          },
        ),
    ],
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? SystemColors.system : Colors.transparent,
          border: Border.all(
            color: selected ? SystemColors.system : SystemColors.lineStrong,
          ),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: SystemText.body.copyWith(
              fontSize: 15,
              color: selected ? SystemColors.background : SystemColors.ink,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Строка списка: заголовок, пояснение, значение справа.
class SystemRow extends StatelessWidget {
  const SystemRow({
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.color,
    super.key,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: SystemText.body.copyWith(color: color)),
                  if (subtitle != null)
                    Text(subtitle!, style: SystemText.small),
                ],
              ),
            ),
            if (value != null)
              // Ограничение, а не Flexible: иначе значение отходит от края.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.45,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    value!,
                    textAlign: TextAlign.end,
                    style: SystemText.data,
                  ),
                ),
              ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: trailing,
              ),
            if (onTap != null && trailing == null)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: SystemColors.muted,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {this.trailing, super.key});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 32, bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: SystemText.heading),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

void showMessage(BuildContext context, String text, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action));
}

/// Лист снизу: заголовок и форма, которая поднимается над клавиатурой.
Future<T?> showSystemSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: SystemText.title)),
                IconButton(
                  tooltip: 'Закрыть',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            builder(context),
          ],
        ),
      ),
    ),
  ),
);
