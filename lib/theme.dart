import 'package:flutter/material.dart';

const kBrandBlue = Color(0xFF1F5AA6);
const kPayPalYellow = Color(0xFFFFC439);

/// One Material 3 colour scheme and text theme for the whole app.
ThemeData buildTheme(Brightness brightness) {
  // "fidelity" keeps the primary colour close to the brand blue in the mockups.
  var scheme = ColorScheme.fromSeed(
    seedColor: kBrandBlue,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
  );
  if (brightness == Brightness.light) {
    // Pale blue containers, as in the mockups.
    scheme = scheme.copyWith(
      primary: kBrandBlue,
      primaryContainer: const Color(0xFFD6E3FF),
      onPrimaryContainer: const Color(0xFF0B2F63),
    );
  }
  final rounded12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
    // 48dp minimum touch targets everywhere.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(48, 48), shape: const StadiumBorder()),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: const StadiumBorder()),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(minimumSize: const Size(48, 48))),
    chipTheme: ChipThemeData(shape: rounded12),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
