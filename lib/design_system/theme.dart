import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'layout.dart';

/// Thème clair officiel : Poppins pour les titres, Inter pour les textes.
ThemeData buildKatchiTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: KatchiColors.blue).copyWith(
    primary: KatchiColors.blue,
    onPrimary: KatchiColors.white,
    secondary: KatchiColors.orange,
    // Bleu nuit et non blanc sur l'orange : contraste 6,8:1 au lieu de 2,4:1.
    onSecondary: KatchiColors.night,
    surface: KatchiColors.white,
    onSurface: KatchiColors.night,
    onSurfaceVariant: KatchiColors.nightMuted,
    error: KatchiColors.danger,
    onError: KatchiColors.white,
  );

  TextStyle title(double size, FontWeight weight) => TextStyle(
    fontFamily: 'Poppins',
    fontSize: size,
    fontWeight: weight,
    height: 1.25,
    letterSpacing: 0,
    color: KatchiColors.night,
  );
  TextStyle text(double size, {FontWeight weight = FontWeight.w400}) =>
      TextStyle(
        fontFamily: 'Inter',
        fontSize: size,
        fontWeight: weight,
        height: 1.45,
        letterSpacing: 0,
        color: KatchiColors.night,
      );

  final textTheme = TextTheme(
    headlineMedium: title(28, FontWeight.w700),
    headlineSmall: title(22, FontWeight.w700),
    titleLarge: title(18, FontWeight.w600),
    titleMedium: title(16, FontWeight.w600),
    titleSmall: title(14, FontWeight.w600),
    bodyLarge: text(15),
    bodyMedium: text(14),
    bodySmall: text(13),
    labelLarge: title(15, FontWeight.w600),
    labelMedium: text(12, weight: FontWeight.w500),
    labelSmall: text(11, weight: FontWeight.w500),
  );

  // Repère visible pour la navigation au clavier.
  final focusSide = WidgetStateProperty.resolveWith<BorderSide?>(
    (states) => states.contains(WidgetState.focused)
        ? const BorderSide(color: KatchiColors.night, width: 2.5)
        : null,
  );

  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Inter',
    textTheme: textTheme,
    scaffoldBackgroundColor: KatchiColors.background,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: KatchiColors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? KatchiColors.blue
              : KatchiColors.nightMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return text(
          12,
          weight: selected ? FontWeight.w600 : FontWeight.w500,
        ).copyWith(
          color: selected ? KatchiColors.blue : KatchiColors.nightMuted,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.small),
        textStyle: textTheme.labelLarge,
      ).copyWith(side: focusSide),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            minimumSize: const Size(48, 50),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            shape: const RoundedRectangleBorder(
              borderRadius: KatchiRadius.small,
            ),
            textStyle: textTheme.labelLarge,
          ).copyWith(
            side: WidgetStateProperty.resolveWith(
              (states) =>
                  focusSide.resolve(states) ??
                  const BorderSide(color: Color(0x590755D9)),
            ),
          ),
    ),
    checkboxTheme: CheckboxThemeData(
      side: const BorderSide(color: KatchiColors.nightMuted, width: 1.5),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(5)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: KatchiColors.white,
      shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.large),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyLarge,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: KatchiColors.blue,
      linearTrackColor: Color(0x260755D9),
      linearMinHeight: 8,
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: KatchiColors.blue,
      unselectedLabelColor: KatchiColors.nightMuted,
      indicatorColor: KatchiColors.blue,
      dividerColor: KatchiColors.border,
      labelStyle: textTheme.titleSmall,
      unselectedLabelStyle: textTheme.titleSmall,
    ),
  );
}
