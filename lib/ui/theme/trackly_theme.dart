import 'package:material_ui/material_ui.dart';

/// Design 2 "Nocturne" design tokens (pure AMOLED black, four surface levels,
/// flat status colours, no glows). See docs/UI_HANDOFF_DESIGN2.md for the spec.
class TracklyColors {
  TracklyColors._();

  // Surfaces
  static const Color bg = Color(0xFF000000);
  static const Color surface1 = Color(0xFF08080B); // cards, rows, tiles, inputs
  static const Color surface2 = Color(0xFF101015); // icon buttons, logo tiles
  static const Color surface3 = Color(0xFF18181F); // tracks, skeleton, toggle off
  static const Color sheet = Color(0xFF050508);
  static const Color dialog = Color(0xFF07070A);
  static const Color boardColumn = Color(0xFF030305);
  static const Color logPanel = Color(0xFF020203);

  // Hairlines
  static const Color line = Color(0x17FFFFFF); // white @ 9%
  static const Color line2 = Color(0x2BFFFFFF); // white @ 17%

  // Text
  static const Color text = Color(0xFFF5F5F7);
  static const Color text2 = Color(0xFFAEAEBA);
  static const Color text3 = Color(0xFF82828F);

  // Status (flat fills, text and borders only. Never glow.)
  static const Color applied = Color(0xFF3DA9FF);
  static const Color test = Color(0xFFFFB224);
  static const Color interview = Color(0xFFB07CFF);
  static const Color offer = Color(0xFF2BFFA8);
  static const Color rejected = Color(0xFFFF5C7A);

  static const Color success = Color(0xFF2BFFA8);
  static const Color danger = Color(0xFFFF5C7A);
  static const Color warn = Color(0xFFFFB224);

  // Glass bars (dock, detail footer, toasts): rgba(8,8,10,.82) + blur 20
  // Solid (no live blur): a backdrop blur over constantly-updating content
  // flickered on some Android GPUs.
  static const Color glass = Color(0xF508080A);
  static const double glassBlur = 20;

  // Scrims
  static const Color scrimSheet = Color(0xC7000000); // .78
  static const Color scrimDialog = Color(0xD1000000); // .82
  static const Color scrimMenu = Color(0xE0000000); // .88

  /// Tint recipe used by chips and active pills: mix(colour n%, black).
  static Color tint(Color c, double amount) =>
      Color.alphaBlend(c.withValues(alpha: amount), bg);
}

/// Design tokens and Material 3 themes for Trackly.
class TracklyTheme {
  TracklyTheme._();

  // Legacy names kept so existing screens keep compiling.
  static const Color primaryIndigo = Color(0xFF4F46E5);
  static const Color lightPrimary = Color(0xFF4338CA);
  static const Color darkPrimary = Color(0xFFFFFFFF);
  static const Color accentViolet = TracklyColors.interview;
  static const Color accentSky = TracklyColors.applied;

  static const Color darkCanvas = TracklyColors.bg;
  static const Color darkSurface = TracklyColors.surface1;
  static const Color darkSurfaceHigh = TracklyColors.surface2;

  static const Color lightCanvas = Color(0xFFF3F6FC);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceHigh = Color(0xFFE9EFFA);

  // Fonts (bundled in assets/fonts)
  static const String fontDisplay = 'SpaceGrotesk';
  static const String fontBody = 'Inter';
  static const String fontMono = 'JetBrainsMono';

  // Motion tokens
  static const Duration fastDuration = Duration(milliseconds: 150);
  static const Duration standardDuration = Duration(milliseconds: 250);
  static const Duration smoothDuration = Duration(milliseconds: 400);
  static const Duration enterDuration = Duration(milliseconds: 550);
  static const Curve smoothCurve = Cubic(0.2, 0.7, 0.2, 1.0);
  static const Curve springCurve = Cubic(0.34, 1.56, 0.64, 1.0);

  // Radii
  static const double inputRadius = 14;
  static const double cardRadius = 22;
  static const double tileRadius = 26;
  static const double dialogRadius = 28;
  static const double sheetRadius = 30;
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

  /// Nocturne: the only theme the app uses right now (main.dart forces dark).
  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primaryIndigo,
      brightness: Brightness.dark,
    ).copyWith(
      primary: Colors.white,
      onPrimary: Colors.black,
      secondary: TracklyColors.text2,
      onSecondary: Colors.black,
      surface: TracklyColors.bg,
      onSurface: TracklyColors.text,
      onSurfaceVariant: TracklyColors.text2,
      surfaceContainerLowest: TracklyColors.bg,
      surfaceContainerLow: TracklyColors.surface1,
      surfaceContainer: TracklyColors.surface1,
      surfaceContainerHigh: TracklyColors.surface2,
      surfaceContainerHighest: TracklyColors.surface3,
      outline: TracklyColors.line2,
      outlineVariant: TracklyColors.line,
      error: TracklyColors.danger,
      onError: Colors.black,
    );
    return _baseTheme(scheme, scaffoldBg: TracklyColors.bg);
  }

  static TextStyle _display(TextStyle? s, double size, FontWeight w) =>
      (s ?? const TextStyle()).copyWith(
        fontFamily: fontDisplay,
        fontSize: size,
        fontWeight: w,
        letterSpacing: -0.02 * size,
      );

  static TextTheme _textTheme(ThemeData base, Color text) {
    final t = base.textTheme.apply(bodyColor: text, displayColor: text);
    return t.copyWith(
      displayLarge: _display(t.displayLarge, 44, FontWeight.w700),
      displayMedium: _display(t.displayMedium, 34, FontWeight.w700),
      displaySmall: _display(t.displaySmall, 30, FontWeight.w700),
      headlineLarge: _display(t.headlineLarge, 28, FontWeight.w700),
      headlineMedium: _display(t.headlineMedium, 24, FontWeight.w600),
      headlineSmall: _display(t.headlineSmall, 22, FontWeight.w600),
      titleLarge: _display(t.titleLarge, 20, FontWeight.w600),
      titleMedium: t.titleMedium?.copyWith(
        fontFamily: fontBody,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      titleSmall: t.titleSmall?.copyWith(
        fontFamily: fontBody,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: t.bodyLarge?.copyWith(fontFamily: fontBody, fontSize: 16),
      bodyMedium: t.bodyMedium?.copyWith(fontFamily: fontBody, fontSize: 14),
      bodySmall: t.bodySmall?.copyWith(fontFamily: fontBody, fontSize: 12),
      labelLarge: t.labelLarge?.copyWith(
        fontFamily: fontBody,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      labelMedium: t.labelMedium?.copyWith(
        fontFamily: fontBody,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: t.labelSmall?.copyWith(fontFamily: fontBody, fontSize: 12),
    );
  }

  static ThemeData _baseTheme(
    ColorScheme scheme, {
    required Color scaffoldBg,
  }) {
    final isDark = scheme.brightness == Brightness.dark;
    final fieldFill = isDark
        ? TracklyColors.surface1
        : Colors.white.withValues(alpha: 0.72);
    final subtleBorder = isDark
        ? TracklyColors.line
        : const Color(0xFF0F172A).withValues(alpha: 0.10);
    final strongBorder = isDark
        ? TracklyColors.line2
        : const Color(0xFF0F172A).withValues(alpha: 0.16);

    final base = ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      fontFamily: fontBody,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontBody,
      textTheme: _textTheme(base, scheme.onSurface),
      scaffoldBackgroundColor: scaffoldBg,
      canvasColor: scaffoldBg,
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
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: fontDisplay,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          color: scheme.onSurface,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? TracklyColors.surface1 : Colors.white,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(cardRadius),
          side: BorderSide(color: subtleBorder),
        ),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        elevation: 0,
        backgroundColor:
            isDark ? TracklyColors.dialog : const Color(0xFFF8FAFF),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(dialogRadius),
          side: BorderSide(color: strongBorder),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.black
              : TracklyColors.text2,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : TracklyColors.surface3,
        ),
        trackOutlineColor: WidgetStateProperty.all(TracklyColors.line2),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : Colors.transparent,
        ),
        checkColor: WidgetStateProperty.all(Colors.black),
        side: const BorderSide(color: TracklyColors.line2, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: TracklyColors.dialog,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: TracklyColors.line2),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: TracklyColors.text,
        linearTrackColor: TracklyColors.surface3,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldFill,
        hintStyle: TextStyle(
          color: isDark ? TracklyColors.text3 : null,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide(color: subtleBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide(color: subtleBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(inputRadius),
          borderSide: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.7)
                : scheme.primary,
            width: 1.2,
          ),
        ),
      ),
      // Primary action = white pill with black text.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: isDark ? Colors.white : null,
          foregroundColor: isDark ? Colors.black : null,
          disabledBackgroundColor:
              isDark ? Colors.white.withValues(alpha: 0.35) : null,
          disabledForegroundColor:
              isDark ? Colors.black.withValues(alpha: 0.6) : null,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: fontBody,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: isDark ? TracklyColors.surface2 : null,
          foregroundColor: isDark ? TracklyColors.text : null,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: strongBorder),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: fontBody,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: isDark ? TracklyColors.text : null,
          minimumSize: const Size(0, 44),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: fontBody,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide(color: subtleBorder),
        backgroundColor: isDark ? TracklyColors.surface1 : Colors.white,
        selectedColor: isDark
            ? Colors.white.withValues(alpha: 0.12)
            : scheme.primary.withValues(alpha: 0.14),
        labelStyle: TextStyle(
          fontFamily: fontBody,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? TracklyColors.surface2 : const Color(0xFF0F172A),
        contentTextStyle: const TextStyle(
          fontFamily: fontBody,
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        shape: StadiumBorder(side: BorderSide(color: strongBorder)),
      ),
      dividerTheme: DividerThemeData(
        color: subtleBorder,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
