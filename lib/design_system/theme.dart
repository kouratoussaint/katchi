import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'layout.dart';
import 'palette.dart';

/// Thème officiel : Poppins pour les titres, Inter pour les textes.
ThemeData buildKatchiTheme([KatchiPalette palette = KatchiPalette.light]) {
  final p = palette;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: KatchiColors.blue,
        brightness: p.dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: p.button,
        onPrimary: p.onButton,
        secondary: KatchiColors.orange,
        // Pour un petit texte. Le blanc demande l'orange foncé et 18 px.
        onSecondary: KatchiColors.night,
        surface: p.page,
        onSurface: p.ink,
        onSurfaceVariant: p.soft,
        error: p.danger,
      );

  TextStyle title(double size, FontWeight weight) => TextStyle(
    fontFamily: 'Poppins',
    fontSize: size,
    fontWeight: weight,
    height: 1.25,
    letterSpacing: 0,
    color: p.ink,
  );
  TextStyle text(double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: weight,
        height: 1.4,
        letterSpacing: 0,
        color: p.ink,
      );

  final textTheme = TextTheme(
    headlineMedium: title(24, FontWeight.w600),
    headlineSmall: title(20, FontWeight.w600),
    titleLarge: title(18, FontWeight.w600),
    titleMedium: title(15, FontWeight.w600),
    titleSmall: text(14, weight: FontWeight.w500).copyWith(height: 20 / 14),
    bodyLarge: text(15, weight: FontWeight.w500),
    bodyMedium: text(14).copyWith(height: 20 / 14),
    // Hauteurs paires : centré dans une ligne, le texte reste net.
    bodySmall: text(13, weight: FontWeight.w500).copyWith(height: 18 / 13),
    labelLarge: title(15, FontWeight.w600),
    labelMedium: text(12, weight: FontWeight.w500),
    labelSmall: text(11, weight: FontWeight.w500),
  );

  // Repère visible pour la navigation au clavier.
  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused)
        ? BorderSide(color: p.ink, width: 2.5)
        : null,
  );

  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Inter',
    textTheme: textTheme,
    extensions: [p],
    scaffoldBackgroundColor: p.page,
    iconTheme: IconThemeData(color: p.ink),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? p.accent : p.soft,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return text(
          12,
          weight: selected ? FontWeight.w600 : FontWeight.w500,
        ).copyWith(color: selected ? p.accent : p.soft);
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
        backgroundColor: p.button,
        foregroundColor: p.onButton,
        disabledBackgroundColor: p.tint,
        disabledForegroundColor: p.soft,
        shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.small),
        textStyle: textTheme.labelLarge,
      ).copyWith(side: focusSide),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: p.accent,
        minimumSize: const Size(48, 48),
        textStyle: textTheme.titleSmall,
      ).copyWith(side: focusSide),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? KatchiColors.blue
            : p.dark
            ? const Color(0xFF8497C9)
            : const Color(0xFF62729C),
      ),
      thumbColor: const WidgetStatePropertyAll(KatchiColors.white),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: p.tint,
      border: const OutlineInputBorder(
        borderRadius: KatchiRadius.small,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: KatchiRadius.small,
        borderSide: BorderSide(color: p.accent, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: KatchiRadius.small,
        borderSide: BorderSide(color: p.danger, width: 2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: KatchiRadius.small,
        borderSide: BorderSide(color: p.danger, width: 2),
      ),
      errorStyle: textTheme.titleSmall?.copyWith(color: p.danger),
      // La couleur des boutons serait illisible sur un fond sombre.
      labelStyle: textTheme.bodyLarge?.copyWith(color: p.soft),
      floatingLabelStyle: textTheme.bodyLarge?.copyWith(color: p.accent),
      helperStyle: textTheme.bodySmall?.copyWith(color: p.soft),
      hintStyle: textTheme.bodyLarge?.copyWith(color: p.soft),
    ),
  );
}
