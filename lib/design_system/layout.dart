import 'package:material_ui/material_ui.dart';

abstract final class KatchiRadius {
  static const small = BorderRadius.all(Radius.circular(12));
  static const medium = BorderRadius.all(Radius.circular(16));
  static const large = BorderRadius.all(Radius.circular(20));
}

abstract final class KatchiLayout {
  /// Largeur à partir de laquelle la barre latérale remplace la barre basse.
  static const wideBreakpoint = 840.0;
  static const mobileMaxWidth = 560.0;

  /// Sur ordinateur, le contenu occupe la largeur ; la limite ne joue que sur
  /// les fenêtres très allongées.
  static const wideMaxWidth = 1400.0;
}

extension KatchiLayoutContext on BuildContext {
  bool get isWide =>
      MediaQuery.sizeOf(this).width >= KatchiLayout.wideBreakpoint;

  /// Petit téléphone : chaque ligne compte.
  bool get isShort => !isWide && MediaQuery.sizeOf(this).height < 700;

  /// Marge latérale du contenu des pages.
  double get pageMargin => isWide ? 32 : 20;
}
