import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import 'devices_state.dart';

/// Appareils vus par Bluetooth mais que le réseau ne permet pas de joindre.
/// Séparés des autres, et sans action : rien ne prouve qu'un envoi marcherait.
class UnreachableNearby extends ConsumerWidget {
  const UnreachableNearby({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearby = switch (ref.watch(discoveryProvider)) {
      DiscoveryResults(:final nearby) => nearby,
      _ => const <NearbyPeer>[],
    };
    if (nearby.isEmpty) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: KatchiCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Proches, sur un autre réseau',
                      style: textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Vus par Bluetooth. Reliez les deux appareils au même '
                    'Wi-Fi ou à un point d’accès.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: KatchiColors.nightMuted,
                    ),
                  ),
                ],
              ),
            ),
            RowList(
              children: [
                for (final peer in nearby)
                  KatchiRow(
                    icon: deviceIcon(peer.platform),
                    color: KatchiColors.nightMuted,
                    title: peer.name,
                    subtitle: '${peer.platform.label} • Non joignable',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
