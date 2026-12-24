import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';

/// Appareils à proximité. Aucun appareil ne doit apparaître ici sans preuve de
/// connectivité, fournie par la découverte réseau (Lot 03).
class NearbyDevicesSection extends StatelessWidget {
  const NearbyDevicesSection({super.key, this.onOpenAll});

  /// Ouvre la page complète. Nul lorsque la section y est déjà affichée.
  final VoidCallback? onOpenAll;

  @override
  Widget build(BuildContext context) {
    return KatchiCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (onOpenAll != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(
                'Appareils à proximité',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: KatchiColors.night,
              ),
              onTap: onOpenAll,
            ),
          const EmptyState(
            icon: Icons.devices_rounded,
            title: 'Aucun appareil détecté',
            message:
                'La recherche d’appareils n’est pas encore disponible dans '
                'cette version.',
          ),
        ],
      ),
    );
  }
}
