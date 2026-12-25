import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
import '../devices/devices_state.dart';
import '../devices/discovery_guide.dart';
import '../pairing/pairing_state.dart';
import '../transfers/transfers_state.dart';
import 'file_thumb.dart';
import 'send_state.dart';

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

  /// Une application d'Android ne sert à rien ailleurs : autant le dire avant.
  Future<void> _choose(
    Device device,
    List<FileItem> items,
    ValueChanged<Device> send,
  ) async {
    ref.read(playSoundProvider)(KatchiSound.tap);
    final apps = items.any(
      (item) => item is InstalledApp || item.name.endsWith('.apk'),
    );
    if (apps && device.platform != DevicePlatform.android) {
      final confirmed = await confirmAction(
        context,
        title: 'Envoyer quand même\u00A0?',
        message:
            'Ces applications s’installent seulement sur un téléphone Android. '
            '${device.name} pourra juste les garder.',
        confirmLabel: 'Envoyer',
        cancelLabel: 'Choisir un autre',
      );
      if (!confirmed || !mounted) return;
    }
    send(device);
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
    final guide = discoveryGuide(discovery);
    final onSelect = checked.isEmpty || busy ? null : actions?.sendTo;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final asList =
        devices.length > Radar.spots.length ||
        scale > 1.15 ||
        MediaQuery.sizeOf(context).height < 560;

    Widget device(Device device) => _Peer(
      key: ValueKey(device.id),
      device: device,
      asRow: asList,
      onTap: onSelect == null ? null : () => _choose(device, checked, onSelect),
    );
    final bag = _Bag(checked);

    return KatchiPage.fill(
      title: 'À qui l’envoyer\u00A0?',
      flood: KatchiPalette.send,
      onBack: () => context.go(AppDestination.send.path),
      body: FillOrScroll(
        padding: const EdgeInsets.only(bottom: 16),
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
              TchiGuide(
                pose: busy ? TchiPose.wait : guide.pose,
                text: busy
                    ? 'Un partage est déjà en cours. Encore un peu de '
                          'patience.'
                    : guide.text,
                size: 96,
              ),
              const SizedBox(height: 10),
              if (guide.button case final label?) ...[
                FilledButton(onPressed: search, child: Text(label)),
                const SizedBox(height: 10),
              ],
              ButtonPair(
                first: SoftButton(
                  label: 'Besoin d’aide\u00A0?',
                  onPressed: () => context.go(AppRoutes.sendHelp),
                ),
                second: ref.watch(canScanQrProvider)
                    ? SoftButton(
                        icon: Icons.qr_code_scanner_rounded,
                        label: 'Scanner',
                        onPressed: checked.isEmpty || busy
                            ? null
                            : () => context.go(AppRoutes.sendScanner),
                      )
                    : null,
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
        dimension: 96,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 78,
              height: 78,
              clipBehavior: Clip.antiAlias,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: KatchiColors.white, width: 4),
              ),
              decoration: BoxDecoration(
                color: context.palette.tint,
                borderRadius: BorderRadius.circular(22),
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
                    color: KatchiColors.orange,
                    borderRadius: BorderRadius.all(Radius.circular(9)),
                  ),
                  child: Text(
                    '$count',
                    textScaler: TextScaler.noScaling,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: KatchiColors.night, height: 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Peer extends StatelessWidget {
  const _Peer({
    super.key,
    required this.device,
    required this.asRow,
    required this.onTap,
  });

  final Device device;
  final bool asRow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final badge = DeviceBadge(
      name: device.name,
      platform: device.platform,
      size: asRow ? 46 : 58,
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Envoyer à ${device.name}, ${device.platform.label}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: KatchiRadius.medium,
        child: asRow
            ? KatchiRow(
                leading: badge,
                title: device.name,
                subtitle: device.platform.label,
              )
            : SizedBox(
                width: 128,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      badge,
                      const SizedBox(height: 4),
                      Text(
                        device.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: textTheme.titleSmall?.copyWith(height: 1.2),
                      ),
                      Text(device.platform.label, style: textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
