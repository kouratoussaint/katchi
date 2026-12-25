import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../design_system/design_system.dart';
import '../pairing/address_dialog.dart';
import '../pairing/pairing_state.dart';
import 'nearby_devices_section.dart';
import 'unreachable_nearby.dart';

class DevicesPage extends ConsumerWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pairing = ref.read(pairingControllerProvider.notifier);
    return KatchiPage(
      title: 'Appareils à proximité',
      onBack: () => context.go(AppDestination.home.path),
      children: [
        NearbyDevicesSection(onPair: pairing.pairWithDevice),
        const UnreachableNearby(),
        const SizedBox(height: 16),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              if (ref.watch(canScanQrProvider)) ...[
                KatchiLinkTile(
                  icon: Icons.qr_code_scanner_rounded,
                  title: 'Scanner un QR Code',
                  subtitle: 'Affiché dans Recevoir sur l’autre appareil',
                  onTap: () => context.go(AppRoutes.scanner),
                ),
                const Divider(height: 1, color: KatchiColors.border),
              ],
              KatchiLinkTile(
                icon: Icons.dialpad_rounded,
                title: 'Saisir une adresse',
                subtitle: 'Si l’appareil n’apparaît pas dans la recherche',
                onTap: () async {
                  final entered = await askForAddress(context);
                  if (entered case (final address, final port)) {
                    await pairing.pairWithAddress(address, port);
                  }
                },
              ),
              const Divider(height: 1, color: KatchiColors.border),
              KatchiLinkTile(
                icon: Icons.wifi_tethering_rounded,
                title: 'Pas de Wi-Fi commun ?',
                subtitle: 'Relier les deux appareils par un point d’accès',
                onTap: () => context.go(AppRoutes.withoutWifi),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
