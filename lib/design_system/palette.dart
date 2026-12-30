import 'package:material_ui/material_ui.dart';

import 'colors.dart';

/// Couleurs d'un écran, tirées de la palette officielle. Les textes et les
/// boutons s'y adaptent : écran clair, sombre, d'envoi ou de réception.
@immutable
class KatchiPalette extends ThemeExtension<KatchiPalette> {
  const KatchiPalette({
    this.dark = false,
    required this.page,
    required this.pageEnd,
    this.card = KatchiColors.white,
    required this.tint,
    this.panel = const Color(0xFFEFF4FE),
    this.panelEnd = const Color(0xFFDCE8FC),
    this.ink = KatchiColors.night,
    this.soft = const Color(0xFF405078),
    required this.line,
    this.accent = KatchiColors.blue,
    this.button = KatchiColors.blue,
    this.onButton = KatchiColors.white,
    required this.track,
    this.danger = KatchiColors.danger,
    this.wave = KatchiColors.blue,
    this.good = const Color(0xFF0B6B43),
    this.goodTint = const Color(0xFFD9F4E3),
    this.shadow = const Color(0x140A3C91),
    this.icons = 'clair',
  });

  static const light = KatchiPalette(
    page: KatchiColors.background,
    pageEnd: Color(0xFFE7EFFC),
    tint: Color(0xFFEAF1FE),
    line: Color(0xFFDDE7F8),
    track: Color(0xFFCFDCF5),
  );

  static const night = KatchiPalette(
    dark: true,
    page: Color(0xFF0A1535),
    pageEnd: Color(0xFF0C1C48),
    card: Color(0xFF14234D),
    tint: Color(0xFF1D2F61),
    panel: Color(0xFF0D1A40),
    panelEnd: Color(0xFF0A1535),
    ink: KatchiColors.white,
    soft: Color(0xFFB5C4EA),
    line: Color(0xFF263A72),
    accent: Color(0xFF7FB0FF),
    track: Color(0xFF2E427D),
    danger: Color(0xFFFF9C9C),
    wave: Color(0xFF7FB0FF),
    good: Color(0xFF8DE8B8),
    goodTint: Color(0xFF14463A),
    shadow: Color(0x33000000),
    icons: 'sombre',
  );

  /// Tout ce qui part est bleu.
  static const send = KatchiPalette(
    page: Color(0xFFF1F6FF),
    pageEnd: Color(0xFFC9DDFF),
    tint: Color(0xFFE3EDFF),
    line: Color(0xFFCBDDFB),
    track: Color(0xFFC3D6F8),
  );

  /// Tout ce qui arrive est orange.
  static const receive = KatchiPalette(
    page: Color(0xFFFFF6EA),
    pageEnd: Color(0xFFFFDDB5),
    tint: Color(0xFFFFEED8),
    line: Color(0xFFFBDDB8),
    track: Color(0xFFFFD9AE),
    wave: KatchiColors.orange,
    shadow: Color(0x1A8A4300),
  );

  /// Les mêmes, en écran sombre : une lueur suffit.
  KatchiPalette get atNight => switch (this) {
    send => night._glow(const Color(0xFF10357F), KatchiColors.blueLight),
    receive => night._glow(const Color(0xFF4A2A10), KatchiColors.orange),
    _ => night,
  };

  KatchiPalette _glow(Color end, Color wave) => KatchiPalette(
    dark: true,
    page: page,
    pageEnd: end,
    card: card,
    tint: tint,
    panel: panel,
    panelEnd: panelEnd,
    ink: ink,
    soft: soft,
    line: line,
    accent: accent,
    track: track,
    danger: danger,
    wave: wave,
    good: good,
    goodTint: goodTint,
    shadow: shadow,
    icons: icons,
  );

  final bool dark;

  /// Fond de l'écran, en dégradé du haut vers le bas.
  final Color page;
  final Color pageEnd;

  /// Cartes, bulles et boutons secondaires.
  final Color card;

  /// Pastilles et champs, posés sur une carte.
  final Color tint;

  /// Barre latérale.
  final Color panel;
  final Color panelEnd;
  final Color ink;
  final Color soft;
  final Color line;
  final Color accent;
  final Color button;
  final Color onButton;
  final Color track;
  final Color danger;

  /// Ondes et vagues.
  final Color wave;

  /// Étiquette d'une réussite, et son fond.
  final Color good;
  final Color goodTint;
  final Color shadow;

  /// Teinte des icônes dessinées.
  final String icons;

  Gradient get background => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [page, pageEnd],
  );

  List<BoxShadow> get lift => [
    BoxShadow(color: shadow, blurRadius: 14, offset: const Offset(0, 4)),
  ];

  @override
  KatchiPalette copyWith() => this;

  @override
  KatchiPalette lerp(KatchiPalette? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

extension KatchiPaletteContext on BuildContext {
  KatchiPalette get palette => Theme.of(this).extension<KatchiPalette>()!;
}
