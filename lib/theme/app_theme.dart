import 'package:flutter/material.dart';

class AppTheme {
  // Brand Teal Accents
  static const Color primaryTeal = Color(0xFF00897B); // Teal 600
  static const Color darkPrimaryTeal = Color(0xFF26A69A); // Teal 400
  static const Color darkAccentTeal = Color(0xFF80CBC4); // Teal 200

  // Dark Palette Canvas & Surfaces
  static const Color darkScaffold = Color(0xFF0F1515);
  static const Color darkSurface = Color(0xFF172020);
  static const Color darkSurfaceContainer = Color(0xFF1E2A2A);
  static const Color darkBorder = Color(0xFF293B3B);

  static ThemeData get lightTheme {
    final base = ThemeData(
      colorSchemeSeed: primaryTeal,
      useMaterial3: true,
      brightness: Brightness.light,
    );
    return base.copyWith(
      scaffoldBackgroundColor: const Color(0xFFF9FBFB),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        foregroundColor: Color(0xFF1A2222),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 1.5,
        shadowColor: Colors.black.withAlpha(20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE5ECEC)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE2EBEB),
        thickness: 1,
      ),
    );
  }

  static ThemeData get darkTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: darkPrimaryTeal,
      brightness: Brightness.dark,
    ).copyWith(
      primary: darkPrimaryTeal,
      onPrimary: Colors.black,
      secondary: darkAccentTeal,
      onSecondary: Colors.black,
      surface: darkSurface,
      onSurface: const Color(0xFFEAEFEF),
      outline: darkBorder,
      outlineVariant: const Color(0xFF233232),
      surfaceContainer: darkSurfaceContainer,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: darkScaffold,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkScaffold,
        foregroundColor: Color(0xFFEAEFEF),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: darkBorder),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
        modalBackgroundColor: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: darkBorder,
        thickness: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: darkSurfaceContainer,
        labelStyle: const TextStyle(color: Color(0xFFD4E0E0)),
        side: const BorderSide(color: darkBorder),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: darkPrimaryTeal, width: 1.5),
        ),
      ),
    );
  }

  // --- Dynamic Semantic Color Helpers ---

  static bool isDark(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark;
  }

  static Color badgeBackground(BuildContext context) {
    return isDark(context) ? const Color(0xFF0F322F) : const Color(0xFFE0F2F1);
  }

  static Color badgeBorder(BuildContext context) {
    return isDark(context) ? const Color(0xFF1D5550) : const Color(0xFF80CBC4);
  }

  static Color badgeText(BuildContext context) {
    return isDark(context) ? const Color(0xFF80CBC4) : const Color(0xFF004D40);
  }

  static Color highlightContainer(BuildContext context) {
    return isDark(context) ? const Color(0xFF132B29) : const Color(0xFFE0F2F1);
  }

  static Color highlightText(BuildContext context) {
    return isDark(context) ? const Color(0xFFA7F3D0) : const Color(0xFF004D40);
  }

  static Color softContainer(BuildContext context) {
    return isDark(context) ? const Color(0xFF1B2626) : const Color(0xFFF5F5F5);
  }

  static Color subtleText(BuildContext context) {
    return isDark(context) ? const Color(0xFF9EABAB) : const Color(0xFF616161);
  }
}
