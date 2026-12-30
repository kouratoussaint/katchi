import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../app/router.dart';
import '../../core/models/device.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../devices/device_peer.dart';
import '../devices/devices_state.dart';
import '../devices/nearby_wifi.dart';
import '../devices/nearby_wifi_card.dart';
import '../groups/group_strip.dart';
import '../receive/hotspot_state.dart';
import '../send/send_state.dart';

/// Appareils prêts à recevoir, autour de la personne. En toucher un ouvre le
/// choix des fichiers, déjà à son nom.
class Nearby extends ConsumerStatefulWidget {
  const Nearby({super.key});

  @override
  ConsumerState<Nearby> createState() => _NearbyState();
}

class _NearbyState extends ConsumerState<Nearby> {
  bool _visible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    if (!visible) return;
    // Hors de la construction : la recherche change l'état affiché.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(deviceActionsProvider)?.lookAround?.call();
    });
  }

  void _choose(Device device) {
    ref.read(sendTargetControllerProvider.notifier).choose(device);
    ref.read(sendTabProvider.notifier).show(SendTab.all);
    announceSection(ref, AppDestination.send);
    final packed = ref.read(sendSelectionProvider).checked.isNotEmpty;
    context.go(packed ? AppRoutes.bag : AppDestination.send.path);
  }

  String _status(DiscoveryState state, {required bool canHost}) =>
      switch (state) {
        DiscoveryIdle() =>
          'Touchez Chercher pour voir les appareils autour de vous.',
        DiscoveryPermissionNeeded() =>
          'J’ai besoin de votre accord. Sans question à l’écran, ouvrez '
              'Réglages, Confidentialité, Réseau local.',
        DiscoveryNoNetwork() when canHost =>
          'Pas de Wi-Fi ici. Touchez Recevoir, et je crée le mien.',
        DiscoveryNoNetwork() =>
          'Pas de Wi-Fi ici. Mettez les deux appareils sur le même Wi-Fi, même '
              'sans Internet.',
        DiscoveryFailed() =>
          'Je n’arrive pas à chercher. Vérifiez votre Wi-Fi.',
        DiscoveryResults(nearby: [final peer, ...]) =>
          '${peer.name} est tout près, mais pas sur le même Wi-Fi.',
        DiscoveryResults(searching: true) =>
          'Je cherche… Votre proche ouvre KATCHI et touche Recevoir.',
        DiscoveryResults() =>
          'Personne pour l’instant. Votre proche ouvre KATCHI et touche '
              'Recevoir.',
      };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(discoveryProvider);
    final search = ref.watch(deviceActionsProvider)?.search;
    final canHost = ref.watch(hotspotActionsProvider) != null;
    final devices = state is DiscoveryResults
        ? state.devices
        : const <Device>[];
    return KatchiCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Appareils à proximité',
                    style: textTheme.titleMedium,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: search == null
                    ? null
                    : () {
                        ref.read(playSoundProvider)(KatchiSound.tap);
                        search();
                      },
                icon: const Icon(KatchiIcons.actualiser, size: 20),
                label: const Text('Chercher'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          NearbyWifiCard(
            padding: const EdgeInsets.only(bottom: 10),
            quiet: devices.isNotEmpty,
          ),
          if (devices.isEmpty && !ref.watch(nearbyWifiProvider).found)
            Row(
              children: [
                IconTile(
                  child: Icon(
                    KatchiIcons.antenne,
                    size: 27,
                    color: palette.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _status(state, canHost: canHost),
                      style: textTheme.bodyMedium?.copyWith(
                        color: palette.soft,
                      ),
                    ),
                  ),
                ),
              ],
            )
          else if (devices.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final device in devices)
                    DevicePeer(
                      key: ValueKey(device.id),
                      device: device,
                      width: 112,
                      onTap: () => _choose(device),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          GroupStrip(onGroup: (group) => context.go(AppRoutes.group(group.id))),
        ],
      ),
    );
  }
}
