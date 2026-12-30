import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../devices/device_peer.dart';
import '../devices/devices_state.dart';
import '../devices/discovery_guide.dart';
import '../devices/nearby_wifi.dart';
import '../devices/nearby_wifi_card.dart';
import '../groups/group_strip.dart';
import '../groups/groups_state.dart';
import '../receive/hotspot_button.dart';
import '../receive/hotspot_state.dart';
import '../pairing/pairing_state.dart';
import '../transfers/transfers_state.dart';
import 'file_thumb.dart';
import 'send_state.dart';
import 'send_to.dart';

/// Choix du destinataire. Seuls les appareils qui répondent vraiment
/// apparaissent.
class RecipientPage extends ConsumerStatefulWidget {
  const RecipientPage({super.key});

  @override
  ConsumerState<RecipientPage> createState() => _RecipientPageState();
}

class _RecipientPageState extends ConsumerState<RecipientPage> {
  @override
  void initState() {
    super.initState();
    // Choisir une personne suppose de la chercher.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(discoveryProvider) is DiscoveryIdle) {
        ref.read(deviceActionsProvider)?.search();
      }
    });
  }

  static int _count(DiscoveryState? state) =>
      state is DiscoveryResults ? state.devices.length : 0;

  @override
  Widget build(BuildContext context) {
    final discovery = ref.watch(discoveryProvider);
    ref.listen(discoveryProvider, (before, now) {
      if (_count(now) > _count(before)) {
        ref.read(playSoundProvider)(KatchiSound.found);
      }
    });
    final checked = ref.watch(sendSelectionProvider).checked;
    final actions = ref.watch(sendActionsProvider);
    final search = ref.watch(deviceActionsProvider)?.search;
    final busy = ref.watch(transferBusyProvider);
    final devices = discovery is DiscoveryResults
        ? discovery.devices
        : const <Device>[];
    final canScan = ref.watch(canScanQrProvider);
    final hotspot = ref.watch(hotspotStateProvider);
    final canHost = ref.watch(hotspotActionsProvider) != null;
    final guide = devices.isEmpty && canHost
        ? hotspotGuide(hotspot, offline: discovery is DiscoveryNoNetwork) ??
              discoveryGuide(discovery, canScan: canScan)
        : devices.isEmpty && ref.watch(nearbyWifiProvider).found
        ? (
            pose: TchiPose.show,
            text:
                'Votre proche a créé un Wi-Fi. Rejoignez-le, et je le '
                'trouverai.',
            button: null,
          )
        : discoveryGuide(discovery, canScan: canScan);
    final ready = checked.isNotEmpty && !busy;
    // Sans réseau, le code de l'autre appareil contient souvent le sien.
    final scanFirst = canScan && discovery is DiscoveryNoNetwork;
    final VoidCallback? scan = ready
        ? () => context.go(AppRoutes.sendScanner)
        : null;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final asList =
        devices.length > (context.isShort ? 2 : Radar.spots.length) ||
        scale > 1.15 ||
        MediaQuery.sizeOf(context).height < 560;

    // De chaque côté de la sacoche, sans jamais la couvrir.
    final side =
        (MediaQuery.sizeOf(context).width -
            2 * context.pageMargin -
            _Bag.size) /
        2;
    Widget device(Device device) => DevicePeer(
      key: ValueKey(device.id),
      device: device,
      asRow: asList,
      width: min(side * 0.9, 128),
      onTap: !ready || actions == null
          ? null
          : () => sendToDevice(context, ref, device, checked),
    );
    final bag = _Bag(checked);

    return KatchiPage.fill(
      title: 'À qui l’envoyer\u00A0?',
      flood: KatchiPalette.send,
      onBack: () => context.go(AppRoutes.bag),
      action: canHost
          ? HelpButton(onPressed: () => context.go(AppRoutes.sendHelp))
          : null,
      body: WithFooter(
        footer: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scanFirst) ...[
              FilledButton.icon(
                onPressed: scan,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Scanner son code'),
              ),
              const SizedBox(height: 10),
            ] else if (guide.button case final label?) ...[
              FilledButton(onPressed: search, child: Text(label)),
              const SizedBox(height: 10),
            ],
            ButtonPair(
              first: canHost
                  ? const HotspotButton()
                  : SoftButton(
                      label: 'Besoin d’aide\u00A0?',
                      onPressed: () => context.go(AppRoutes.sendHelp),
                    ),
              second: scanFirst
                  ? SoftButton(label: 'Réessayer', onPressed: search)
                  : canScan
                  ? SoftButton(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scanner',
                      onPressed: scan,
                    )
                  : null,
            ),
          ],
        ),
        children: [
          Expanded(
            child: asList && devices.isNotEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.pageMargin,
                    ),
                    child: Column(
                      children: [for (final found in devices) device(found)],
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 230),
                    child: Radar(
                      active: discovery is DiscoveryResults,
                      center: bag,
                      children: [
                        for (final (i, found) in devices.indexed)
                          (Radar.spots[i], device(found)),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          BottomPanel(
            children: [
              NearbyWifiCard(
                padding: const EdgeInsets.only(bottom: 8),
                quiet: devices.isNotEmpty,
              ),
              TchiGuide(
                pose: busy ? TchiPose.wait : guide.pose,
                text: busy
                    ? 'Un partage est déjà en cours. Encore un peu de '
                          'patience.'
                    : guide.text,
                size: context.isShort ? 76 : 96,
              ),
              // Personne ici et aucun groupe : trouver un réseau d'abord.
              if (devices.isNotEmpty || ref.watch(groupsProvider).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: GroupStrip(
                    onCard: false,
                    enabled: checked.isNotEmpty && actions?.sendToGroup != null,
                    onGroup: (group) => sendToGroup(context, ref, group),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ce qui part, au centre de la recherche.
class _Bag extends StatelessWidget {
  const _Bag(this.items);

  static const size = 96.0;

  final List<FileItem> items;

  @override
  Widget build(BuildContext context) {
    final count = items.length;
    return Semantics(
      label:
          'À envoyer : $count ${count < 2 ? 'élément' : 'éléments'}, '
          '${formatBytes(totalBytes(items))}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 78,
              height: 78,
              clipBehavior: Clip.antiAlias,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: context.palette.card, width: 4),
              ),
              decoration: BoxDecoration(
                color: context.palette.tint,
                borderRadius: BorderRadius.circular(22),
                boxShadow: context.palette.lift,
              ),
              child: items.isEmpty
                  ? null
                  : FileThumb(item: items.first, iconSize: 36),
            ),
            if (count > 1)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 28),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  alignment: Alignment.center,
                  height: 28,
                  decoration: const BoxDecoration(
                    color: KatchiColors.blue,
                    borderRadius: BorderRadius.all(Radius.circular(9)),
                  ),
                  child: Text(
                    '$count',
                    textScaler: TextScaler.noScaling,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: KatchiColors.white, height: 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
