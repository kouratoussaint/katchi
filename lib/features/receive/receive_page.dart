import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';
import 'receive_state.dart';

class ReceivePage extends ConsumerWidget {
  const ReceivePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(receiveStateProvider);
    final actions = ref.watch(receiveActionsProvider);
    final requests = ref.watch(incomingRequestsProvider).length;
    return KatchiPage(
      title: 'Recevoir des fichiers',
      onBack: () => context.go(AppDestination.home.path),
      children: [
        const FeatureNotice(
          feature: KatchiFeature.receiving,
          message:
              'La réception de fichiers n’est pas encore disponible dans '
              'cette version.',
        ),
        KatchiCard(
          child: switch (state) {
            ReceiveInactive() => EmptyState(
              icon: Icons.file_download_off_outlined,
              title: 'Réception inactive',
              message:
                  'Cet appareil n’est pas visible par les autres et ne peut '
                  'rien recevoir pour le moment.',
              action: actions == null
                  ? null
                  : FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: KatchiColors.orange,
                        foregroundColor: KatchiColors.night,
                      ),
                      onPressed: actions.start,
                      child: const Text('Activer la réception'),
                    ),
            ),
            ReceivePermissionNeeded() => EmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'Autorisation nécessaire',
              message:
                  'KATCHI a besoin d’accéder au réseau local pour que les '
                  'appareils proches puissent vous trouver.',
              action: FilledButton(
                onPressed: actions?.requestPermission,
                child: const Text('Autoriser'),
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
            ReceiveReady(:final deviceName) => EmptyState(
              icon: Icons.wifi_tethering_rounded,
              tone: StateTone.success,
              title: 'Prêt à recevoir',
              message:
                  'Les appareils du même réseau voient celui-ci sous le nom '
                  '«\u00A0$deviceName\u00A0». Vous devrez accepter chaque demande.',
              action: TintedButton(
                icon: Icons.stop_circle_outlined,
                label: 'Arrêter la réception',
                onPressed: actions?.stop,
              ),
            ),
          },
        ),
        const SizedBox(height: 16),
        KatchiCard(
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
        ),
      ],
    );
  }
}
