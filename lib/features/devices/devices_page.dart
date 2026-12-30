import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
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
    final wide = context.isWide;
    final discovery = ref.watch(discoveryProvider);
    final search = ref.watch(deviceActionsProvider)?.search;
    final paired = ref.watch(pairedIdsProvider);
    final pairing = ref.read(pairingControllerProvider.notifier);
    final guide = discoveryGuide(discovery);
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final devices = discovery is DiscoveryResults
        ? discovery.devices
        : const <Device>[];

    final hero = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: wide ? 216 : 150,
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: Radar(
                  active: discovery is DiscoveryResults,
                  center: Container(
                    width: wide ? 84 : 62,
                    height: wide ? 84 : 62,
                    decoration: BoxDecoration(
                      gradient: KatchiColors.blueFill,
                      shape: BoxShape.circle,
                      boxShadow: palette.lift,
                    ),
                    child: Icon(
                      ref.watch(devicePlatformProvider).isMobile
                          ? Icons.smartphone_rounded
                          : Icons.laptop_rounded,
                      size: wide ? 40 : 30,
                      color: KatchiColors.white,
                    ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Center(
                  child: Tchi(pose: guide.pose, size: wide ? 164 : 122),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: MaxWidth(
            430,
            child: Semantics(
              liveRegion: true,
              child: Text(
                guide.text,
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        const NearbyWifiCard(padding: EdgeInsets.only(bottom: 12)),
        Center(
          child: MaxWidth(
            320,
            child: SizedBox(
              width: double.infinity,
              child: guide.button == null
                  ? SoftButton(
                      icon: Icons.refresh_rounded,
                      iconColor: palette.accent,
                      label: 'Chercher encore',
                      onPressed: search,
                    )
                  : FilledButton(onPressed: search, child: Text(guide.button!)),
            ),
          ),
        ),
      ],
    );

    final found = Section(
      title: 'Autour de vous',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final device in devices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Surface(
                child: KatchiRow(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                  leading: DeviceBadge(
                    name: device.name,
                    platform: device.platform,
                    size: 42,
                  ),
                  title: device.name,
                  subtitle: device.platform.label,
                  trailing: paired.contains(device.id)
                      ? const StatusChip('Relié')
                      : TextButton(
                          onPressed: () => pairing.pairWithDevice(device),
                          child: Text(
                            'Relier',
                            semanticsLabel: 'Relier ${device.name}',
                          ),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
    final help = KatchiCard(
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
            Divider(height: 1, color: palette.line),
          ],
          KatchiLinkTile(
            icon: Icons.help_outline_rounded,
            title: 'Besoin d’aide\u00A0?',
            subtitle: 'Votre proche n’apparaît pas',
            onTap: () => context.go(AppRoutes.devicesHelp),
          ),
        ],
      ),
    );
    const known = Section(title: 'Appareils retenus', child: TrustedList());
    const gap = SizedBox(height: 22);
    return KatchiPage(
      title: AppDestination.devices.label,
      onBack: wide ? null : () => context.go(AppDestination.settings.path),
      children: wide
          ? [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: [hero, gap, help])),
                  const SizedBox(width: 40),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (devices.isNotEmpty) ...[
                          found,
                          const SizedBox(height: 14),
                        ],
                        known,
                      ],
                    ),
                  ),
                ],
              ),
            ]
          : [
              hero,
              gap,
              if (devices.isNotEmpty) ...[found, const SizedBox(height: 14)],
              help,
              gap,
              known,
            ],
    );
  }
}
