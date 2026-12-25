import 'package:material_ui/material_ui.dart';

import '../palette.dart';

/// Icônes dessinées pour KATCHI, penchées comme les lettres du logo.
enum KatchiIcon {
  photo,
  video,
  musique,
  document,
  dossier,
  application,
  tout,
  telephone,
  ordinateur,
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

  /// Vrai sur un fond bleu.
  final bool onAccent;

  @override
  Widget build(BuildContext context) {
    final shade = onAccent ? 'blanc' : context.palette.icons;
    return Image.asset(
      'assets/icones/${icon.name}_$shade.webp',
      width: size * 1.25,
      height: size * 1.25,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
  }
}

/// Icône dans sa pastille.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.child, this.size = 42});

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
        color: context.palette.tint,
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: child,
    );
  }
}
