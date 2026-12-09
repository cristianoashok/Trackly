import 'package:material_ui/material_ui.dart';

/// Design tokens and Material 3 light/dark themes for Trackly's calm,
/// faded-glossy ("glassmorphic") interface.
class TracklyTheme {
  TracklyTheme._();

  // Brand & semantic colors (high contrast in both dark Obsidian & light Satin).
  static const Color primaryIndigo = Color(0xFF4F46E5);
  static const Color lightPrimary = Color(0xFF4338CA);
  static const Color darkPrimary = Color(0xFF818CF8);
  static const Color accentViolet = Color(0xFF7C3AED);
  static const Color accentSky = Color(0xFF38BDF8);

  // Canvases
  static const Color darkCanvas = Color(0xFF090E1A);
  static const Color darkSurface = Color(0xFF121A2B);
  static const Color darkSurfaceHigh = Color(0xFF1A253B);

  static const Color lightCanvas = Color(0xFFF3F6FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFE9EFFA);

  // Motion & layout tokens
  static const Duration fastDuration = Duration(milliseconds: 140);
  static const Duration standardDuration = Duration(milliseconds: 240);
  static const Duration smoothDuration = Duration(milliseconds: 340);
  static const Curve smoothCurve = Curves.easeOutCubic;

  static const double cardRadius = 18;
  static const double pillRadius = 999;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primaryIndigo,
      brightness: Brightness.light,
      primary: lightPrimary,
      secondary: const Color(0xFF6366F1),
      surface: lightSurface,
    ).copyWith(
      surfaceContainerHighest: lightSurfaceHigh,
      outlineVariant: const Color(0xFF0F172A).withValues(alpha: 0.10),
    );
    return _baseTheme(scheme, scaffoldBg: lightCanvas);
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primaryIndigo,
      brightness: Brightness.dark,
      primary: darkPrimary,
      secondary: const Color(0xFFA5B4FC),
      surface: darkSurface,
    ).copyWith(
      surfaceContainerHighest: darkSurfaceHigh,
      onSurface: const Color(0xFFF8FAFC),
      onSurfaceVariant: const Color(0xFF94A3B8),
      outlineVariant: Colors.white.withValues(alpha: 0.12),
    );
    return _baseTheme(scheme, scaffoldBg: darkCanvas);
  }

  static ThemeData _baseTheme(
    ColorScheme scheme, {
    required Color scaffoldBg,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final fieldFill = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.72);
    final subtleBorder = isDark
        ? Colors.white.withValues(alpha: 0.13)
        : const Color(0xFF0F172A).withValues(alpha: 0.10);

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      visualDensity: VisualDensity.standard,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.72),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: subtleBorder),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor:
            isDark ? const Color(0xFF141D31) : const Color(0xFFF8FAFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.14)
                : const Color(0xFF0F172A).withValues(alpha: 0.08),
          ),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          side: BorderSide(color: subtleBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 42),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(pillRadius),
        ),
        side: BorderSide(color: subtleBorder),
        backgroundColor: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : Colors.white.withValues(alpha: 0.68),
        selectedColor: scheme.primary.withValues(alpha: isDark ? 0.24 : 0.14),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? const Color(0xFF1E293B) : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: subtleBorder,
        thickness: 0.8,
        space: 1,
      ),
    );
  }
}
