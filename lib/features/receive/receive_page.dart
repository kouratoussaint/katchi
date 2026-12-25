import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../design_system/design_system.dart';
import 'hotspot_state.dart';
import 'qr_panel.dart';
import '../transfers/transfers_state.dart';
import 'receive_state.dart';

class ReceivePage extends ConsumerWidget {
  const ReceivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(receiveStateProvider);
    final actions = ref.watch(receiveActionsProvider);
    final requests = ref.watch(incomingRequestsProvider).length;
    final stop = TintedButton(
      icon: Icons.stop_circle_outlined,
      label: 'Arrêter la réception',
      onPressed: actions?.stop,
    );
    final status = KatchiCard(
      child: switch (state) {
        ReceiveInactive() => EmptyState(
          icon: Icons.file_download_off_outlined,
          title: 'Réception inactive',
          message: 'Les autres appareils du réseau ne voient pas celui-ci.',
          action: actions == null
              ? null
              : FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: KatchiColors.orange,
                    foregroundColor: KatchiColors.night,
                  ),
                  onPressed: actions.start,
                  child: Text('Activer la réception'),
                ),
        ),
        ReceiveStarting() => const EmptyState(
          illustration: SizedBox.square(
            dimension: 44,
            child: CircularProgressIndicator(semanticsLabel: 'Démarrage'),
          ),
          title: 'Démarrage…',
          message: 'KATCHI prépare une connexion chiffrée.',
        ),
        ReceiveFailed() => EmptyState(
          icon: Icons.error_outline_rounded,
          tone: StateTone.danger,
          title: 'Démarrage impossible',
          message:
              'Vérifiez le Wi-Fi et le pare-feu de cet appareil, puis '
              'réessayez.',
          action: FilledButton.icon(
            onPressed: actions?.start,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Réessayer'),
          ),
        ),
        ReceiveNoNetwork() => EmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'Aucun réseau local',
          message:
              'Connectez les deux appareils au même Wi-Fi ou au même '
              'point d’accès. Internet n’est pas nécessaire.',
          action: FilledButton.icon(
            onPressed: actions?.start,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Réessayer'),
          ),
        ),
        ReceiveReady(:final deviceName, announcement: Announcement.active) =>
          EmptyState(
            icon: Icons.wifi_tethering_rounded,
            tone: StateTone.success,
            title: 'Prêt à recevoir',
            message:
                'Les appareils du même réseau voient celui-ci sous le nom '
                '«\u00A0$deviceName\u00A0».',
            action: stop,
          ),
        ReceiveReady(:final announcement) => EmptyState(
          icon: Icons.visibility_off_outlined,
          title: 'Joignable par QR Code ou adresse',
          message: switch (announcement) {
            Announcement.pending =>
              'Si le système demande l’accès au réseau local, acceptez : '
                  'cet appareil apparaîtra dans les recherches.',
            Announcement.denied =>
              'Pour apparaître dans les recherches, autorisez KATCHI dans '
                  'Réglages, Confidentialité, Réseau local.',
            _ =>
              'Ce réseau ne permet pas d’apparaître dans les recherches '
                  'des autres appareils.',
          },
          action: stop,
        ),
      },
    );
    final inbox = KatchiCard(
      padding: EdgeInsets.zero,
      child: KatchiLinkTile(
        icon: Icons.move_to_inbox_rounded,
        title: 'Demandes entrantes',
        subtitle: switch (requests) {
          0 => 'Aucune demande en attente',
          1 => '1 demande en attente',
          _ => '$requests demandes en attente',
        },
        onTap: () => context.go(AppRoutes.incomingRequests),
      ),
    );
    final hotspot = ref.watch(hotspotStateProvider);
    final links = Column(
      children: [
        inbox,
        const SizedBox(height: 16),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: KatchiLinkTile(
            icon: Icons.wifi_tethering_rounded,
            title: switch (hotspot) {
              HotspotOn() => 'Point d’accès actif',
              _ => 'Pas de Wi-Fi commun ?',
            },
            subtitle: switch (hotspot) {
              HotspotOn(:final access) => 'Réseau ${access.ssid}',
              _ => 'Relier les deux appareils par un point d’accès',
            },
            onTap: () => context.go(AppRoutes.withoutWifi),
          ),
        ),
      ],
    );
    const gap = SizedBox(height: 16);
    return KatchiPage(
      title: 'Recevoir des fichiers',
      onBack: () => context.go(AppDestination.home.path),
      children: [
        if (state is! ReceiveReady) ...[
          status,
          gap,
          links,
        ] else if (context.isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Column(children: [status, gap, links])),
              const SizedBox(width: 24),
              Expanded(
                child: QrPanel(ready: state, onRenew: actions?.renewQr),
              ),
            ],
          )
        else ...[
          status,
          gap,
          QrPanel(ready: state, onRenew: actions?.renewQr),
          gap,
          links,
        ],
      ],
    );
  }
}
