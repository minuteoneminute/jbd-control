import 'package:flutter/material.dart';

// Original RONIC favicon colors.
const ronicGreen = Color(0xff3ca500), ronicOrange = Color(0xffed5d18);

/// Shared text roles. Values stay distinct from navigation and explanations.
abstract final class RonicType {
  static const double caption = 12;
  static const double body = 14;
  static const double section = 16;
  static const double heading = 20;
  static const double value = 24;
  static const double hero = 28;
}

abstract final class RonicSpace {
  static const double small = 8;
  static const double content = 12;
  static const double page = 16;
  static const double section = 24;
}

abstract final class RonicShape {
  static const double control = 12;
  static const double card = 16;
  static const double sheet = 20;
}

// Dark defaults retained for non-widget painters and external callers.
const accentGreen = Color(0xff8bd34b),
    accentOrange = Color(0xffff9a5c),
    muted = Color(0xffaeb5bc),
    surface = Color(0xff1d2023),
    backgroundColor = Color(0xff111315),
    outline = Color(0xff4c555e),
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
      muted: Color(0xffaeb5bc),
      surface: Color(0xff1d2023),
      backgroundColor: Color(0xff111315),
      outline: Color(0xff68727c),
      brandTint: Color(0xff2e4320),
      warning: Color(0xffffc36a),
      error: Color(0xffffaaa0),
      text: Color(0xffeef0f2));
  static const light = RonicPalette(
      accentGreen: Color(0xff286900),
      accentOrange: Color(0xffa4400b),
      accentRed: Color(0xffb3261e),
      muted: Color(0xff515b65),
      surface: Color(0xffffffff),
      backgroundColor: Color(0xfff5f6f7),
      outline: Color(0xff78838e),
      brandTint: Color(0xffe1efd5),
      warning: Color(0xff835000),
      error: Color(0xffb3261e),
      text: Color(0xff20262c));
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
  TextStyle text(double size, {bool strong = false, bool secondary = false}) =>
      TextStyle(
          fontFamily: 'Lato',
          fontSize: size,
          height: 1.4,
          fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
          color: secondary ? p.muted : p.text);
  final buttonStyle = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
      textStyle: WidgetStatePropertyAll(
          text(RonicType.body, strong: true).copyWith(height: 1.2)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(RonicShape.control))));
  return ThemeData(
      useMaterial3: true,
      fontFamily: 'Lato',
      textTheme: TextTheme(
          displayLarge: text(RonicType.hero, strong: true),
          displayMedium: text(RonicType.value, strong: true),
          displaySmall: text(RonicType.value, strong: true),
          headlineLarge: text(RonicType.heading, strong: true),
          headlineMedium: text(RonicType.heading, strong: true),
          headlineSmall: text(RonicType.section, strong: true),
          titleLarge: text(RonicType.section, strong: true),
          titleMedium: text(RonicType.body, strong: true),
          titleSmall: text(RonicType.caption, strong: true),
          bodyLarge: text(RonicType.body),
          bodyMedium: text(RonicType.body),
          bodySmall: text(RonicType.caption, secondary: true),
          labelLarge: text(RonicType.body, strong: true),
          labelMedium: text(RonicType.caption, strong: true),
          labelSmall: text(RonicType.caption, strong: true)),
      chipTheme: ChipThemeData(
          selectedColor: p.brandTint,
          secondarySelectedColor: p.brandTint,
          backgroundColor: p.surface,
          checkmarkColor: p.accentGreen,
          labelStyle: TextStyle(
              fontFamily: 'Lato', fontSize: RonicType.caption, color: p.muted),
          secondaryLabelStyle: TextStyle(
              fontFamily: 'Lato',
              fontSize: RonicType.caption,
              color: p.accentGreen),
          side: BorderSide(color: p.outline.withOpacity(.4)),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RonicShape.control))),
      dialogTheme: DialogTheme(
          backgroundColor: p.surface,
          titleTextStyle: TextStyle(
              fontFamily: 'Lato',
              fontSize: RonicType.section,
              fontWeight: FontWeight.w700,
              color: p.text),
          contentTextStyle: TextStyle(
              fontFamily: 'Lato', fontSize: RonicType.body, color: p.text),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RonicShape.card))),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: p.surface,
          modalBackgroundColor: p.surface,
          shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)))),
      popupMenuTheme: PopupMenuThemeData(
          color: p.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RonicShape.control))),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: p.surface,
          contentTextStyle: TextStyle(
              color: p.text, fontFamily: 'Lato', fontSize: RonicType.body),
          actionTextColor: p.accentGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RonicShape.control))),
      tooltipTheme: TooltipThemeData(
          textStyle: text(RonicType.caption).copyWith(color: p.backgroundColor),
          decoration: BoxDecoration(
              color: p.text,
              borderRadius: BorderRadius.circular(RonicShape.control))),
      expansionTileTheme: const ExpansionTileThemeData(
          tilePadding: EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: EdgeInsets.fromLTRB(14, 0, 14, 14),
          shape: Border(),
          collapsedShape: Border()),
      listTileTheme: ListTileThemeData(
          iconColor: p.muted,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
          minVerticalPadding: 8,
          titleTextStyle: TextStyle(
              fontFamily: 'Lato',
              color: p.text,
              fontSize: RonicType.body,
              fontWeight: FontWeight.w700),
          subtitleTextStyle: TextStyle(
              fontFamily: 'Lato', color: p.muted, fontSize: RonicType.caption)),
      navigationBarTheme: NavigationBarThemeData(
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 22,
              color: states.contains(WidgetState.selected)
                  ? p.accentGreen
                  : p.muted)),
          height: 60,
          labelTextStyle: const WidgetStatePropertyAll(TextStyle(
              fontSize: RonicType.caption, fontWeight: FontWeight.w700)),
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
          margin: const EdgeInsets.symmetric(vertical: 6),
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RonicShape.card))),
      filledButtonTheme: FilledButtonThemeData(
          style: buttonStyle.copyWith(
              backgroundColor:
                  WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? p.text.withOpacity(.12) : scheme.primary),
              foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.disabled) ? p.text.withOpacity(.38) : scheme.onPrimary))),
      textButtonTheme: TextButtonThemeData(style: buttonStyle),
      outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
      segmentedButtonTheme: const SegmentedButtonThemeData(style: ButtonStyle(minimumSize: WidgetStatePropertyAll(Size(48, 48)), tapTargetSize: MaterialTapTargetSize.padded)),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accentGreen, linearTrackColor: p.outline.withOpacity(.25)),
      dividerTheme: DividerThemeData(color: p.outline.withOpacity(.4)),
      inputDecorationTheme: InputDecorationTheme(filled: true, contentPadding: const EdgeInsets.all(RonicSpace.content), fillColor: p.backgroundColor, labelStyle: text(RonicType.body, secondary: true), helperStyle: text(RonicType.caption, secondary: true), hintStyle: text(RonicType.body, secondary: true), errorStyle: text(RonicType.caption).copyWith(color: p.error), errorMaxLines: 4, border: OutlineInputBorder(borderRadius: BorderRadius.circular(RonicShape.control), borderSide: BorderSide.none), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(RonicShape.control), borderSide: BorderSide(color: p.accentGreen, width: 1.5)), errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(RonicShape.control), borderSide: BorderSide(color: p.error)), focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(RonicShape.control), borderSide: BorderSide(color: p.error, width: 1.5))));
}
