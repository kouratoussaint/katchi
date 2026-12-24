import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';

class IncomingRequestsPage extends StatelessWidget {
  const IncomingRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return KatchiPage(
      title: 'Demandes entrantes',
      onBack: () => context.pop(),
      backOnWide: true,
      children: const [
        FeatureNotice(
          feature: KatchiFeature.receiving,
          message:
              'La réception de fichiers n’est pas encore disponible dans '
              'cette version.',
        ),
        KatchiCard(
          child: EmptyState(
            icon: Icons.move_to_inbox_rounded,
            title: 'Aucune demande en attente',
            message:
                'Vous devrez accepter chaque demande avant qu’un fichier ne '
                'soit reçu.',
          ),
        ),
      ],
    );
  }
}
