import 'package:flutter/material.dart';

abstract final class MichiColors {
  static const ink = Color(0xff232923);
  static const muted = Color(0xff71766f);
  static const paper = Color(0xfff7f8f2);
  static const orange = Color(0xffbd482a);
  static const lime = Color(0xffdcebb4);
  static const green = Color(0xff426446);
  static const line = Color(0xffe4e7dd);
}

ThemeData michiTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: MichiColors.green,
    brightness: brightness,
    primary: dark ? MichiColors.lime : MichiColors.ink,
    secondary: dark ? const Color(0xffffaa8a) : MichiColors.orange,
    surface: dark ? const Color(0xff181e19) : MichiColors.paper,
  );
  final theme = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    fontFamily: 'MichiSans',
    fontFamilyFallback: const ['NotoSansJP', 'NotoSansDevanagari'],
    visualDensity: VisualDensity.standard,
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      headlineLarge: theme.textTheme.headlineLarge?.copyWith(
        fontSize: 34,
        fontWeight: FontWeight.w700,
        letterSpacing: -1.2,
      ),
      headlineMedium: theme.textTheme.headlineMedium?.copyWith(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -.8,
      ),
      titleLarge: theme.textTheme.titleLarge?.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
      ),
      titleMedium: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: theme.textTheme.bodyLarge?.copyWith(height: 1.55),
      bodyMedium: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
      labelLarge: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 54),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 52),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xff252d26) : Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 78,
      elevation: 0,
      backgroundColor: dark ? const Color(0xff1d251f) : Colors.white,
      indicatorColor: dark ? const Color(0xff384732) : MichiColors.lime,
      labelTextStyle: WidgetStateProperty.all(
        TextStyle(
          fontFamily: 'MichiSans',
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
