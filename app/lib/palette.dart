import 'package:flutter/material.dart';

// Original favicon colors, with lighter accents for text on dark surfaces.
const ronicGreen = Color(0xff3ca500),
    ronicOrange = Color(0xffed5d18),
    accentGreen = Color(0xff8bd34b),
    accentOrange = Color(0xffff9a5c),
    muted = Color(0xffa7afa3),
    surface = Color(0xff1a211a),
    backgroundColor = Color(0xff101610),
    outline = Color(0xff34402e),
    brandTint = Color(0xff2e4320);

ThemeData ronicTheme() => ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: backgroundColor,
      colorScheme: const ColorScheme.dark(
          primary: accentGreen,
          onPrimary: backgroundColor,
          primaryContainer: brandTint,
          onPrimaryContainer: accentGreen,
          secondary: accentOrange,
          onSecondary: backgroundColor,
          secondaryContainer: Color(0xff4b2b1d),
          onSecondaryContainer: accentOrange,
          surface: surface,
          onSurface: Color(0xffeff2ea),
          onSurfaceVariant: muted,
          outline: outline,
          error: Color(0xffffa899)),
      appBarTheme: const AppBarTheme(
          backgroundColor: backgroundColor,
          surfaceTintColor: Colors.transparent),
      cardTheme: CardTheme(
          color: surface,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
      navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: surface, indicatorColor: brandTint),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: ronicGreen,
              foregroundColor: backgroundColor,
              minimumSize: const Size(48, 48))),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: accentGreen, linearTrackColor: outline),
      dividerTheme: const DividerThemeData(color: outline),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: backgroundColor,
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none)),
    );
