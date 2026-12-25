import 'package:material_ui/material_ui.dart';

import 'colors.dart';

/// Couleurs d'un écran, tirées de la palette officielle. Les textes et les
/// boutons s'y adaptent : écran clair, sombre, d'envoi ou de réception.
@immutable
class KatchiPalette extends ThemeExtension<KatchiPalette> {
  const KatchiPalette({
    required this.dark,
    required this.page,
    required this.tint,
    required this.ink,
    required this.soft,
    required this.line,
    required this.accent,
    required this.button,
    required this.onButton,
    required this.track,
    required this.danger,
    required this.icons,
  });

  static const light = KatchiPalette(
    dark: false,
    page: KatchiColors.white,
    tint: Color(0xFFEEF3FD),
    ink: KatchiColors.night,
    soft: Color(0xFF405078),
    line: Color(0xFFDDE6F7),
    accent: KatchiColors.blue,
    button: KatchiColors.blue,
    onButton: KatchiColors.white,
    track: Color(0xFFCFDCF5),
    danger: KatchiColors.danger,
    icons: 'clair',
  );

  static const night = KatchiPalette(
    dark: true,
    page: Color(0xFF0A1535),
    tint: Color(0xFF152450),
    ink: KatchiColors.white,
    soft: Color(0xFFB5C4EA),
    line: Color(0xFF24366B),
    accent: Color(0xFF6EA6FF),
    button: KatchiColors.blue,
    onButton: KatchiColors.white,
    track: Color(0xFF2A3D76),
    danger: Color(0xFFFF9C9C),
    icons: 'sombre',
  );

  /// Tout ce qui part est bleu.
  static const send = KatchiPalette(
    dark: true,
    page: KatchiColors.blue,
    tint: Color(0xFF2D70E0),
    ink: KatchiColors.white,
    soft: Color(0xFFFFFFFF),
    line: Color(0xFF4A85E5),
    accent: KatchiColors.white,
    button: KatchiColors.white,
    onButton: KatchiColors.night,
    track: Color(0xFF4A85E5),
    danger: KatchiColors.white,
    icons: 'blanc',
  );

  /// Tout ce qui arrive est orange, avec un texte bleu nuit.
  static const receive = KatchiPalette(
    dark: false,
    page: KatchiColors.orange,
    tint: Color(0xFFFFAE59),
    ink: KatchiColors.night,
    soft: KatchiColors.night,
    line: Color(0xFFFFB266),
    accent: KatchiColors.night,
    button: KatchiColors.white,
    onButton: KatchiColors.night,
    track: Color(0xFFFFB266),
    danger: KatchiColors.night,
    icons: 'nuit',
  );

  final bool dark;
  final Color page;

  /// Fond des bulles, pastilles et boutons secondaires.
  final Color tint;
  final Color ink;
  final Color soft;
  final Color line;
  final Color accent;
  final Color button;
  final Color onButton;
  final Color track;
  final Color danger;

  /// Teinte des icônes dessinées.
  final String icons;

  @override
  KatchiPalette copyWith() => this;

  @override
  KatchiPalette lerp(KatchiPalette? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

extension KatchiPaletteContext on BuildContext {
  KatchiPalette get palette => Theme.of(this).extension<KatchiPalette>()!;
}
