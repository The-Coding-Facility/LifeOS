import 'package:flutter/material.dart';

/// Grundfarbe von LifeOS. Alle anderen Farben leitet Material 3 davon ab.
const Color lifeosSeedColor = Color(0xFF2F6F6A);

/// Theme für hellen und dunklen Modus.
///
/// Karten heben sich vom Hintergrund ab: hell weiße Karten auf leicht
/// getöntem Grund, dunkel etwas hellere Karten auf dunklem Grund.
ThemeData buildLifeosTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: lifeosSeedColor,
    brightness: brightness,
  );
  final dark = brightness == Brightness.dark;
  final background = dark ? scheme.surface : scheme.surfaceContainerLow;
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    scaffoldBackgroundColor: background,
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: dark ? 0.35 : 0.5)),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
