import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class TomoTheme {
  TomoTheme._();

  static const Color accent = Color(0xFF0A84FF);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final Color foreground = isDark
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF0B0B0F);
    final Color background = isDark
        ? const Color(0xFF000000)
        : const Color(0xFFF5F5F7);
    final Color card = isDark
        ? const Color(0xFF1C1C1E)
        : const Color(0xFFFFFFFF);
    final Color chip = isDark
        ? const Color(0xFF2C2C2E)
        : const Color(0xFFE9E9EE);
    final Color divider = isDark
        ? const Color(0xFF2C2C2E)
        : const Color(0xFFE3E3E8);

    final ColorScheme scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: Colors.white,
          secondary: accent,
          onSecondary: Colors.white,
          surface: card,
          onSurface: foreground,
          error: const Color(0xFFFF3B30),
        );

    final ThemeData base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
    );

    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: foreground,
        displayColor: foreground,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: foreground,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: divider,
        thickness: 0.6,
        space: 0.6,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: card,
        modalBackgroundColor: card,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: isDark
            ? const Color(0xFF3A3A3C)
            : const Color(0xFFC7C7CC),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: accent,
        inactiveTrackColor: chip,
        thumbColor: Colors.white,
        overlayColor: accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        isDense: true,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark
            ? const Color(0xFF2C2C2E)
            : const Color(0xFF1C1C1E),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class TomoColors {
  TomoColors.of(BuildContext context)
    : isDark = Theme.of(context).brightness == Brightness.dark;

  final bool isDark;

  Color get background =>
      isDark ? const Color(0xFF000000) : const Color(0xFFF5F5F7);

  Color get card => isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);

  Color get text => isDark ? const Color(0xFFFFFFFF) : const Color(0xFF0B0B0F);

  Color get secondary =>
      isDark ? const Color(0xFF8E8E93) : const Color(0xFF6E6E73);

  Color get chip => isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE9E9EE);

  Color get divider =>
      isDark ? const Color(0xFF2C2C2E) : const Color(0xFFE3E3E8);
}
