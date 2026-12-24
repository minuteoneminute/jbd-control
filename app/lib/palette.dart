import 'package:flutter/material.dart';

// Original RONIC favicon colors.
const ronicGreen = Color(0xff3ca500), ronicOrange = Color(0xffed5d18);
// Dark defaults retained for non-widget painters and external callers.
const accentGreen = Color(0xff8bd34b),
    accentOrange = Color(0xffff9a5c),
    muted = Color(0xffa7afa3),
    surface = Color(0xff1a211a),
    backgroundColor = Color(0xff101610),
    outline = Color(0xff34402e),
    brandTint = Color(0xff2e4320);

class RonicPalette {
  final Color accentGreen,
      accentOrange,
      accentRed,
      muted,
      surface,
      backgroundColor,
      outline,
      brandTint,
      warning,
      error,
      text;
  const RonicPalette(
      {required this.accentGreen,
      required this.accentOrange,
      required this.accentRed,
      required this.muted,
      required this.surface,
      required this.backgroundColor,
      required this.outline,
      required this.brandTint,
      required this.warning,
      required this.error,
      required this.text});
  static const dark = RonicPalette(
      accentGreen: Color(0xff8bd34b),
      accentOrange: Color(0xffff9a5c),
      accentRed: Color(0xffff8a80),
      muted: Color(0xffa7afa3),
      surface: Color(0xff1a211a),
      backgroundColor: Color(0xff101610),
      outline: Color(0xff526149),
      brandTint: Color(0xff2e4320),
      warning: Color(0xffffc36a),
      error: Color(0xffffaaa0),
      text: Color(0xffeff2ea));
  static const light = RonicPalette(
      accentGreen: Color(0xff286900),
      accentOrange: Color(0xffa4400b),
      accentRed: Color(0xffb3261e),
      muted: Color(0xff4f5c50),
      surface: Color(0xffffffff),
      backgroundColor: Color(0xfff4f7f1),
      outline: Color(0xff78886f),
      brandTint: Color(0xffe1efd5),
      warning: Color(0xff835000),
      error: Color(0xffb3261e),
      text: Color(0xff1b281b));
}

extension RonicThemeContext on BuildContext {
  RonicPalette get tones => Theme.of(this).brightness == Brightness.light
      ? RonicPalette.light
      : RonicPalette.dark;
}

ThemeData ronicTheme({Brightness brightness = Brightness.dark}) {
  final light = brightness == Brightness.light;
  final p = light ? RonicPalette.light : RonicPalette.dark;
  final scheme =
      ColorScheme.fromSeed(seedColor: ronicGreen, brightness: brightness)
          .copyWith(
              primary: p.accentGreen,
              onPrimary: light ? Colors.white : backgroundColor,
              primaryContainer: p.brandTint,
              onPrimaryContainer: p.accentGreen,
              secondary: p.accentOrange,
              onSecondary: light ? Colors.white : backgroundColor,
              secondaryContainer:
                  light ? const Color(0xffffe3d3) : const Color(0xff4b2b1d),
              onSecondaryContainer: p.accentOrange,
              surface: p.surface,
              onSurface: p.text,
              onSurfaceVariant: p.muted,
              outline: p.outline,
              error: p.error);
  return ThemeData(
      useMaterial3: true,
      fontFamily: 'Lato',
      textTheme: TextTheme(
          displayLarge: TextStyle(
              fontSize: 24, fontWeight: FontWeight.w600, color: p.text),
          headlineLarge: TextStyle(
              fontSize: 22, fontWeight: FontWeight.w600, color: p.text),
          headlineMedium: TextStyle(
              fontSize: 20, fontWeight: FontWeight.w600, color: p.text),
          headlineSmall: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w600, color: p.text),
          titleLarge: TextStyle(
              fontSize: 16, fontWeight: FontWeight.w600, color: p.text),
          titleMedium: TextStyle(
              fontSize: 14, fontWeight: FontWeight.w600, color: p.text),
          titleSmall: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w600, color: p.text),
          bodyLarge: TextStyle(fontSize: 13, height: 1.35, color: p.text),
          bodyMedium: TextStyle(fontSize: 12, height: 1.35, color: p.text),
          bodySmall: TextStyle(fontSize: 12, height: 1.35, color: p.muted),
          labelLarge: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: p.text)),
      chipTheme: ChipThemeData(
          selectedColor: p.brandTint,
          secondarySelectedColor: p.brandTint,
          backgroundColor: p.surface,
          checkmarkColor: p.accentGreen,
          labelStyle:
              TextStyle(fontFamily: 'Lato', fontSize: 12, color: p.muted),
          secondaryLabelStyle:
              TextStyle(fontFamily: 'Lato', fontSize: 12, color: p.accentGreen),
          side: BorderSide(color: p.outline.withOpacity(.4)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
      dialogTheme: DialogTheme(
          titleTextStyle: TextStyle(
              fontFamily: 'Lato',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: p.text),
          contentTextStyle:
              TextStyle(fontFamily: 'Lato', fontSize: 13, color: p.text),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      expansionTileTheme: const ExpansionTileThemeData(
          tilePadding: EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: EdgeInsets.fromLTRB(14, 0, 14, 14),
          shape: Border(),
          collapsedShape: Border()),
      listTileTheme: ListTileThemeData(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          minVerticalPadding: 8,
          titleTextStyle: TextStyle(
              fontFamily: 'Lato',
              color: p.text,
              fontSize: 14,
              fontWeight: FontWeight.w500),
          subtitleTextStyle:
              TextStyle(fontFamily: 'Lato', color: p.muted, fontSize: 12)),
      navigationBarTheme: NavigationBarThemeData(
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 22,
              color: states.contains(WidgetState.selected)
                  ? p.accentGreen
                  : p.muted)),
          height: 60,
          labelTextStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
          backgroundColor: p.surface,
          indicatorColor: p.brandTint),
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.backgroundColor,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
          backgroundColor: p.backgroundColor,
          surfaceTintColor: Colors.transparent),
      cardTheme: CardTheme(
          color: p.surface,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: ronicGreen,
              foregroundColor: backgroundColor,
              minimumSize: const Size(48, 48))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48))),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48))),
      iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
      segmentedButtonTheme: const SegmentedButtonThemeData(
          style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48)), tapTargetSize: MaterialTapTargetSize.padded)),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accentGreen, linearTrackColor: p.outline.withOpacity(.25)),
      dividerTheme: DividerThemeData(color: p.outline.withOpacity(.4)),
      inputDecorationTheme: InputDecorationTheme(filled: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), fillColor: p.backgroundColor, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)));
}
