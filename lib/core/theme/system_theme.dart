import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Токены дизайна. У каждого значения есть источник, он записан в DESIGN.md.
/// Новые цвета, кривые и длительности сначала добавляются туда.
abstract final class SystemColors {
  static const background = Color(0xFF000000);
  static const slate = Color(0xFF191E29);
  static const ink = Color(0xFFEDEDED);

  /// Голос Системы: активное, выбранное, отметка нормы.
  static const system = Color(0xFFBDE3FF);

  /// Заливка рейки.
  static const water = Color(0xFF0066D6);

  /// Штраф и просрочка.
  static const penalty = Color(0xFFD1472B);

  /// Только ранг, уровень и победа.
  static const aura = Color(0xFF6137FF);

  // Производные: альфа основных цветов, а не новые оттенки.
  static final surface = Color.alphaBlend(
    slate.withValues(alpha: 0.6),
    background,
  );
  static final muted = ink.withValues(alpha: 0.64);
  static final line = ink.withValues(alpha: 0.12);
  static final lineStrong = ink.withValues(alpha: 0.4);

  /// Тот же красный, осветлённый для мелкого текста на чёрном.
  static final penaltyText = Color.alphaBlend(
    ink.withValues(alpha: 0.35),
    penalty,
  );
}

abstract final class SystemMotion {
  /// Нажатия и счётчики.
  static const press = Cubic(0.22, 1, 0.36, 1);
  static const pressTime = Duration(milliseconds: 160);

  /// Уровень на рейке.
  static const move = Cubic(0.05, 0.7, 0.1, 1);
  static const moveTime = Duration(milliseconds: 440);

  /// Раскрытие окна Системы.
  static const unfold = Cubic(0.16, 1, 0.3, 1);
  static const unfoldTime = Duration(milliseconds: 450);

  /// Нулевая длительность, если в iOS включено «Уменьшение движения».
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class SystemText {
  static TextStyle _style(
    String family,
    double size,
    FontWeight weight, {
    double height = 1.4,
    double tracking = 0,
    Color? color,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    // Шрифты вариативные: ось wght задаётся явно.
    fontVariations: [FontVariation('wght', weight.value.toDouble())],
    height: height,
    letterSpacing: tracking * size,
    color: color ?? SystemColors.ink,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static final display = _style(
    'Geist',
    48,
    FontWeight.w300,
    height: 1.06,
    tracking: -0.015,
  );
  static final title = _style(
    'Geist',
    28,
    FontWeight.w300,
    height: 1.15,
    tracking: -0.015,
  );
  static final heading = _style('Geist', 18, FontWeight.w600, height: 1.3);
  static final body = _style('Geist', 16, FontWeight.w400);
  static final strong = _style('Geist', 16, FontWeight.w600);
  static final small = _style(
    'Geist',
    14,
    FontWeight.w400,
    color: SystemColors.muted,
  );
  static final data = _style('Geist Mono', 13, FontWeight.w400, tracking: 0.02);
  static final dataMuted = _style(
    'Geist Mono',
    12,
    FontWeight.w400,
    tracking: 0.04,
    color: SystemColors.muted,
  );
}

const pagePadding = 20.0;

ThemeData buildSystemTheme() {
  const scheme = ColorScheme.dark(
    surface: SystemColors.background,
    onSurface: SystemColors.ink,
    primary: SystemColors.system,
    onPrimary: SystemColors.background,
    secondary: SystemColors.water,
    onSecondary: SystemColors.ink,
    error: SystemColors.penalty,
    onError: SystemColors.ink,
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(2),
    borderSide: BorderSide(color: SystemColors.lineStrong),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: SystemColors.background,
    platform: TargetPlatform.iOS,
    fontFamily: 'Geist',
    splashFactory: NoSplash.splashFactory,
    highlightColor: SystemColors.ink.withValues(alpha: 0.05),
    dividerTheme: DividerThemeData(
      color: SystemColors.line,
      thickness: 1,
      space: 1,
    ),
    textTheme: TextTheme(
      bodyLarge: SystemText.body,
      bodyMedium: SystemText.body,
      bodySmall: SystemText.small,
      titleLarge: SystemText.heading,
      titleMedium: SystemText.strong,
      labelLarge: SystemText.strong,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: SystemColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: SystemText.heading,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: SystemColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      labelStyle: SystemText.small,
      hintStyle: SystemText.small,
      enabledBorder: outline,
      border: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: SystemColors.system, width: 1.5),
      ),
      errorBorder: outline.copyWith(
        borderSide: const BorderSide(color: SystemColors.penalty),
      ),
      focusedErrorBorder: outline.copyWith(
        borderSide: const BorderSide(color: SystemColors.penalty, width: 1.5),
      ),
      errorStyle: SystemText.small.copyWith(color: SystemColors.penaltyText),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: SystemColors.slate,
      contentTextStyle: SystemText.body,
      actionTextColor: SystemColors.system,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: SystemColors.lineStrong),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? SystemColors.water
            : SystemColors.slate,
      ),
      thumbColor: const WidgetStatePropertyAll(SystemColors.ink),
      trackOutlineColor: WidgetStatePropertyAll(SystemColors.lineStrong),
    ),
  );
}
