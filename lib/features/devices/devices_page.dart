import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/models/device.dart';
import '../../design_system/design_system.dart';
import '../pairing/pairing_state.dart';
import 'devices_state.dart';
import 'discovery_guide.dart';
import 'nearby_wifi_card.dart';
import 'trusted_list.dart';

/// Appareils proches et appareils retenus.
class DevicesPage extends ConsumerWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discovery = ref.watch(discoveryProvider);
    final search = ref.watch(deviceActionsProvider)?.search;
    final paired = ref.watch(pairedIdsProvider);
    final pairing = ref.read(pairingControllerProvider.notifier);
    final guide = discoveryGuide(discovery);
    final devices = discovery is DiscoveryResults
        ? discovery.devices
        : const <Device>[];

    final around = Section(
      title: 'Autour de vous',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TchiGuide(pose: guide.pose, text: guide.text, size: 100),
          const SizedBox(height: 8),
          const NearbyWifiCard(padding: EdgeInsets.only(bottom: 10)),
          if (guide.button case final label?)
            FilledButton(onPressed: search, child: Text(label)),
          RowList(
            children: [
              for (final device in devices)
                KatchiRow(
                  leading: DeviceBadge(
                    name: device.name,
                    platform: device.platform,
                    size: 42,
                  ),
                  title: device.name,
                  subtitle: device.platform.label,
                  trailing: paired.contains(device.id)
                      ? Text(
                          'Relié',
                          style: Theme.of(context).textTheme.labelMedium,
                        )
                      : TextButton(
                          onPressed: () => pairing.pairWithDevice(device),
                          child: Text(
                            'Relier',
                            semanticsLabel: 'Relier ${device.name}',
                          ),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          KatchiCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                if (ref.watch(canScanQrProvider)) ...[
                  KatchiLinkTile(
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'Scanner un code',
                    subtitle: 'Celui affiché dans Recevoir',
                    onTap: () => context.go(AppRoutes.scanner),
                  ),
                  Divider(height: 1, color: context.palette.line),
                ],
                KatchiLinkTile(
                  icon: Icons.help_outline_rounded,
                  title: 'Besoin d’aide\u00A0?',
                  subtitle: 'Votre proche n’apparaît pas',
                  onTap: () => context.go(AppRoutes.devicesHelp),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    const known = Section(title: 'Appareils retenus', child: TrustedList());
    return KatchiPage(
      title: AppDestination.devices.label,
      onBack: context.isWide
          ? null
          : () => context.go(AppDestination.settings.path),
      children: context.isWide
          ? [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: around),
                  const SizedBox(width: 40),
                  const Expanded(child: known),
                ],
              ),
            ]
          : [around, const SizedBox(height: 26), known],
    );
  }
}
