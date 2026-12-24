import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';

class ReceivePage extends StatelessWidget {
  const ReceivePage({super.key});

  @override
  Widget build(BuildContext context) {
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
        const KatchiCard(
          child: EmptyState(
            icon: Icons.file_download_off_outlined,
            title: 'Réception inactive',
            message:
                'Cet appareil n’est pas visible par les autres et ne peut '
                'rien recevoir pour le moment.',
          ),
        ),
        const SizedBox(height: 16),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: KatchiLinkTile(
            icon: Icons.move_to_inbox_rounded,
            title: 'Demandes entrantes',
            subtitle: 'Aucune demande en attente',
            onTap: () => context.go(AppRoutes.incomingRequests),
          ),
        ),
      ],
    );
  }
}
