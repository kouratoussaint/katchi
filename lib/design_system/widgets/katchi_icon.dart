import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../katchi_icons.dart';
import '../palette.dart';

/// Icônes en couleur de la planche « Concept A » : types de fichiers et
/// appareils.
enum KatchiIcon {
  photo,
  video,
  application,
  musique,
  document,
  dossier,
  dossierRange,
  pdf,
  presentation,
  tableau,
  telephone,
  ordinateur;

  /// Tracés superposés, du fond vers le dessus.
  List<(IconData, Color)> _layers(KatchiPalette palette) {
    final blue = palette.accent;
    final green = palette.dark
        ? const Color(0xFF5FD893)
        : const Color(0xFF0B8A35);
    const orange = Color(0xFFFF9500);
    return switch (this) {
      photo => [(KatchiIcons.photo, blue)],
      video => [(KatchiIcons.video, blue)],
      application => [(KatchiIcons.applis, blue)],
      musique => [
        (
          KatchiIcons.musique,
          palette.dark ? const Color(0xFFFF6DB6) : const Color(0xFFE0218A),
        ),
      ],
      document => [(KatchiIcons.document, blue)],
      dossier => [(KatchiIcons.dossier, orange)],
      dossierRange => const [
        (KatchiIcons.dossier, Color(0xFFFFA000)),
        (KatchiIcons.dossierFilet, KatchiColors.white),
        (KatchiIcons.dossierDevant, Color(0xFFFFC70F)),
      ],
      pdf => const [
        (KatchiIcons.pageCoupee, KatchiColors.white),
        (KatchiIcons.pdf, Color(0xFFE8202E)),
      ],
      presentation => const [
        (KatchiIcons.carre, KatchiColors.white),
        (KatchiIcons.presentation, Color(0xFFFF7A00)),
      ],
      tableau => const [
        (KatchiIcons.carre, KatchiColors.white),
        (KatchiIcons.tableau, Color(0xFF16A36A)),
      ],
      telephone => [(KatchiIcons.telephone, green)],
      ordinateur => [(KatchiIcons.ordinateur, blue)],
    };
  }
}

class DrawnIcon extends StatelessWidget {
  const DrawnIcon(
    this.icon, {
    super.key,
    this.size = 25,
    this.onAccent = false,
  });

  final KatchiIcon icon;
  final double size;

  /// Vrai sur un fond bleu : tout en blanc.
  final bool onAccent;

  @override
  Widget build(BuildContext context) {
    final layers = icon._layers(context.palette);
    return SizedBox.square(
      dimension: size * 1.15,
      child: Stack(
        children: [
          for (final (glyph, color) in onAccent ? [layers.last] : layers)
            Icon(
              glyph,
              size: size * 1.15,
              color: onAccent ? KatchiColors.white : color,
            ),
        ],
      ),
    );
  }
}

/// Icône dans sa pastille.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.child,
    this.size = 42,
    this.bare = false,
  });

  /// Sans fond : l'icône d'un fichier a déjà le sien.
  final bool bare;

  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: bare ? null : context.palette.tint,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: child,
    );
  }
}
