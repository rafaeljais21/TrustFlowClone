import 'package:flutter/material.dart';

/// TrustFlow's look: a print shop's counter. Warm paper, near-black ink, and
/// one deep "ink green" for the things that are verified and paid. Colour is
/// kept for meaning; everything else is ink on paper.
abstract final class Palette {
  // Light
  static const paper = Color(0xFFF5F2EC);
  static const card = Color(0xFFFFFFFF);
  static const hairline = Color(0xFFE4DED2);
  static const ink = Color(0xFF17171A);
  static const muted = Color(0xFF615C53);
  static const green = Color(0xFF0E5A4A);
  static const greenSoft = Color(0xFFDDEDE6);
  static const greenDeep = Color(0xFF083A30);
  static const marigold = Color(0xFFE5A50A);

  // Dark
  static const night = Color(0xFF121211);
  static const nightCard = Color(0xFF1C1B19);
  static const nightLine = Color(0xFF302E2A);
  static const chalk = Color(0xFFEDEAE3);
  static const chalkMuted = Color(0xFFB2ADA3);
  static const mint = Color(0xFF6CCBB0);
  static const mintSoft = Color(0xFF173A32);
}

/// Kept for the PayPal button, which must use PayPal's own colour.
const kPayPalYellow = Color(0xFFFFC439);

/// Tabular digits, so ringgit amounts line up in lists and receipts.
const kTabular = [FontFeature.tabularFigures()];

const kRadius = 12.0;

ThemeData buildTheme(Brightness brightness, {bool highContrast = false}) {
  final light = brightness == Brightness.light;
  final standard = ColorScheme(
    brightness: brightness,
    primary: light ? Palette.green : Palette.mint,
    onPrimary: light ? Colors.white : Palette.night,
    primaryContainer: light ? Palette.greenSoft : Palette.mintSoft,
    onPrimaryContainer: light ? Palette.greenDeep : const Color(0xFFCBEFE3),
    secondary: Palette.marigold,
    onSecondary: Palette.ink,
    secondaryContainer: light ? const Color(0xFFFBEBC8) : const Color(0xFF3D3015),
    onSecondaryContainer: light ? const Color(0xFF5A3D00) : const Color(0xFFF6DDA4),
    tertiary: light ? Palette.ink : Palette.chalk,
    onTertiary: light ? Colors.white : Palette.night,
    error: light ? const Color(0xFFB42318) : const Color(0xFFF59C8F),
    onError: light ? Colors.white : Palette.night,
    errorContainer: light ? const Color(0xFFF9DCD7) : const Color(0xFF4A1D17),
    onErrorContainer: light ? const Color(0xFF7A1A10) : const Color(0xFFFFD9D2),
    surface: light ? Palette.paper : Palette.night,
    onSurface: light ? Palette.ink : Palette.chalk,
    onSurfaceVariant: light ? Palette.muted : Palette.chalkMuted,
    surfaceContainerLowest: light ? Palette.card : Palette.nightCard,
    surfaceContainerLow: light ? const Color(0xFFFAF8F4) : const Color(0xFF181715),
    surfaceContainer: light ? const Color(0xFFF0ECE4) : const Color(0xFF201F1C),
    surfaceContainerHigh: light ? const Color(0xFFEAE5DB) : const Color(0xFF262522),
    surfaceContainerHighest: light ? const Color(0xFFE3DDD1) : const Color(0xFF2E2C28),
    outline: light ? const Color(0xFF8C867B) : const Color(0xFF7A756C),
    outlineVariant: light ? Palette.hairline : Palette.nightLine,
    inverseSurface: light ? Palette.ink : Palette.chalk,
    onInverseSurface: light ? Palette.paper : Palette.night,
    inversePrimary: light ? Palette.mint : Palette.green,
    shadow: Colors.black,
    scrim: Colors.black,
  );
  // High contrast: pure background, no grey text, and borders you can see.
  final strong = light ? Colors.black : Colors.white;
  final scheme = !highContrast
      ? standard
      : standard.copyWith(
          primary: light ? Palette.greenDeep : const Color(0xFFA8EBD7),
          error: light ? const Color(0xFF7A1A10) : const Color(0xFFFFC2B8),
          surface: light ? Colors.white : Colors.black,
          surfaceContainerLowest: light ? Colors.white : Colors.black,
          onSurface: strong,
          onSurfaceVariant: strong,
          outline: strong,
          outlineVariant: strong,
        );

  final base = ThemeData(brightness: brightness, fontFamily: 'Manrope', useMaterial3: true).textTheme;
  TextStyle? tight(TextStyle? s, FontWeight w, [double spacing = -0.3]) =>
      s?.copyWith(fontWeight: w, letterSpacing: spacing, color: scheme.onSurface, fontFeatures: kTabular);
  final text = base.copyWith(
    displaySmall: tight(base.displaySmall, FontWeight.w800, -1),
    headlineLarge: tight(base.headlineLarge, FontWeight.w800, -0.8),
    headlineMedium: tight(base.headlineMedium, FontWeight.w800, -0.8),
    headlineSmall: tight(base.headlineSmall, FontWeight.w800, -0.5),
    titleLarge: tight(base.titleLarge, FontWeight.w800, -0.4),
    titleMedium: tight(base.titleMedium, FontWeight.w700, -0.1),
    titleSmall: tight(base.titleSmall, FontWeight.w700, 0),
    bodyLarge: base.bodyLarge?.copyWith(height: 1.45, fontFeatures: kTabular),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.45, fontFeatures: kTabular),
    bodySmall: base.bodySmall?.copyWith(height: 1.4, color: scheme.onSurfaceVariant, fontFeatures: kTabular),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.1),
    labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w600),
  );

  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius));
  const buttonSize = Size(48, 52);
  const buttonText = TextStyle(fontFamily: 'Manrope', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.1);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: 'Manrope',
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkRipple.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 22),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius + 2),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      subtitleTextStyle: text.bodySmall,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    // 48dp minimum touch targets everywhere; 52 tall for the main actions.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: buttonSize, shape: shape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        shape: shape,
        textStyle: buttonText,
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: scheme.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: buttonText, shape: shape),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surfaceContainerLowest,
      selectedColor: scheme.primaryContainer,
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
      checkmarkColor: scheme.onPrimaryContainer,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelMedium?.copyWith(
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
          color: s.contains(WidgetState.selected) ? scheme.onSurface : scheme.onSurfaceVariant,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? scheme.primary : scheme.surfaceContainerHighest,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
    ),
  );
}
