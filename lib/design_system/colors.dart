import 'package:material_ui/material_ui.dart';

/// Palette officielle KATCHI. Toute modification demande une validation.
abstract final class KatchiColors {
  static const blue = Color(0xFF0755D9);
  static const orange = Color(0xFFFF8500);
  static const night = Color(0xFF071B49);
  static const background = Color(0xFFF4F7FC);
  static const white = Color(0xFFFFFFFF);
  static const success = Color(0xFF16A36A);

  /// Couleur d'erreur, absente du dossier technique et validée au Lot 02 :
  /// rouge des planches, assombri pour rester lisible.
  static const danger = Color(0xFFC81E1E);

  // Dégradés du Concept A, autour des couleurs officielles.
  static const blueLight = Color(0xFF0F63F2);

  /// Bas des grandes surfaces orange. Le blanc, choisi le 30/12/2026, y atteint
  /// 3,3:1 : assez pour un titre, pas pour un petit texte.
  static const orangeDeep = Color(0xFFE56A00);

  static const blueFill = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [blueLight, blue],
  );
  static const orangeFill = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [orange, orangeDeep, orangeDeep],
    stops: [0, 0.6, 1],
  );

  // Nuances obtenues par transparence sur les couleurs officielles.
  static const nightMuted = Color(0xB8071B49);
  static const border = Color(0x14071B49);
  static const blueTint = Color(0x140755D9);
  static const orangeTint = Color(0x24FF8500);
  static const successTint = Color(0x1F16A36A);
  static const dangerTint = Color(0x17C81E1E);
}
