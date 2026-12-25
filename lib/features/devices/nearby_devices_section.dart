import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
import '../../design_system/design_system.dart';
import '../pairing/pairing_state.dart';
import 'devices_state.dart';

/// Appareils à proximité. Aucun appareil ne doit apparaître ici sans preuve de
/// connectivité, fournie par la découverte réseau.
class NearbyDevicesSection extends ConsumerWidget {
  const NearbyDevicesSection({
    super.key,
    this.onOpenAll,
    this.onSelect,
    this.onPair,
  });

  /// Ouvre la page complète. Nul lorsque la section y est déjà affichée.
  final VoidCallback? onOpenAll;

  /// Rend chaque appareil sélectionnable, par exemple comme destinataire.
  final ValueChanged<Device>? onSelect;

  /// Propose l'association des appareils qui ne le sont pas encore.
  final ValueChanged<Device>? onPair;

  static const _previewCount = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discovery = ref.watch(discoveryProvider);
    final actions = ref.watch(deviceActionsProvider);
    final pairedIds = ref.watch(pairedIdsProvider);
    final devices = discovery is DiscoveryResults
        ? discovery.devices
        : const <Device>[];
    final count = devices.isEmpty ? '' : ' (${devices.length})';

    return KatchiCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (onOpenAll != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(
                'Appareils à proximité$count',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: KatchiColors.night,
              ),
              onTap: onOpenAll,
            ),
          switch (discovery) {
            DiscoveryIdle() => EmptyState(
              icon: Icons.devices_rounded,
              title: 'Trouver un appareil',
              message:
                  'Sur l’autre appareil, ouvrez Recevoir et rendez-le visible.',
              action: FilledButton.icon(
                onPressed: actions?.search,
                icon: const Icon(Icons.search_rounded, size: 20),
                label: const Text('Rechercher'),
              ),
            ),
            DiscoveryPermissionNeeded() => EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Autorisation nécessaire',
              message:
                  'KATCHI a besoin d’accéder au réseau local pour trouver les '
                  'appareils proches. Si aucune question ne s’affiche, '
                  'autorisez-la dans Réglages, Confidentialité, Réseau local.',
              action: FilledButton(
                onPressed: actions?.requestPermission,
                child: const Text('Réessayer'),
              ),
            ),
            DiscoveryNoNetwork() => EmptyState(
              icon: Icons.wifi_off_rounded,
              title: 'Aucun réseau local',
              message:
                  'Connectez les deux appareils au même Wi-Fi ou au même '
                  'point d’accès. Internet n’est pas nécessaire.',
              action: _SearchButton(onPressed: actions?.search),
            ),
            DiscoveryFailed() => EmptyState(
              icon: Icons.error_outline_rounded,
              tone: StateTone.danger,
              title: 'La recherche a échoué',
              message: 'Vérifiez votre connexion Wi-Fi, puis réessayez.',
              action: _SearchButton(onPressed: actions?.search),
            ),
            DiscoveryResults(devices: [], searching: true) => const EmptyState(
              illustration: SizedBox.square(
                dimension: 44,
                child: CircularProgressIndicator(
                  semanticsLabel: 'Recherche en cours',
                ),
              ),
              title: 'Recherche en cours…',
              message:
                  'Sur l’autre appareil, ouvrez Recevoir et rendez-le visible.',
            ),
            DiscoveryResults(devices: []) => EmptyState(
              icon: Icons.devices_rounded,
              title: 'Aucun appareil trouvé',
              message:
                  'Sur l’autre appareil, ouvrez Recevoir et rendez-le visible. '
                  'Les deux doivent être sur le même réseau.',
              action: _SearchButton(onPressed: actions?.search),
            ),
            DiscoveryResults() => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: RowList(
                children: [
                  for (final device
                      in onOpenAll == null
                          ? devices
                          : devices.take(_previewCount))
                    DeviceRow(
                      device: device,
                      paired: pairedIds.contains(device.id),
                      onTap: switch ((onSelect, onPair)) {
                        (final select?, _) => () => select(device),
                        (_, final pair?) when !pairedIds.contains(device.id) =>
                          () => pair(device),
                        _ => null,
                      },
                      action: onSelect == null ? 'Associer' : null,
                    ),
                ],
              ),
            ),
          },
        ],
      ),
    );
  }
}

class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.refresh_rounded, size: 20),
      label: const Text('Rechercher à nouveau'),
    );
  }
}
