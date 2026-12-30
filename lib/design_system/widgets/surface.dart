import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';

/// Carte du Concept A : fond blanc, bord fin et ombre douce.
class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.radius = KatchiRadius.medium,
    this.color,
    this.side,
    this.lifted = true,
  });

  final Widget child;
  final BorderRadius radius;
  final Color? color;

  /// Bord d'un élément choisi.
  final BorderSide? side;
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: lifted ? palette.lift : null,
      ),
      child: Material(
        color: color ?? palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: side ?? BorderSide(color: palette.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Étiquette courte : « Terminé », « De confiance ».
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.icon, this.good = true});

  final String label;
  final IconData? icon;

  /// Vert pour une réussite, neutre sinon.
  final bool good;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final ink = good ? palette.good : palette.soft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: good ? palette.goodTint : palette.tint,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: ink),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: ink, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// La même carte sous une liste qui défile : seules les lignes visibles sont
/// créées.
class SliverSurface extends StatelessWidget {
  const SliverSurface({super.key, required this.side, required this.sliver});

  /// Marge de la page.
  final double side;
  final Widget sliver;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: side),
      sliver: DecoratedSliver(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: KatchiRadius.medium,
          border: Border.all(color: palette.line),
          boxShadow: palette.lift,
        ),
        sliver: SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          sliver: sliver,
        ),
      ),
    );
  }
}
