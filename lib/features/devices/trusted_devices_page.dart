import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';

class TrustedDevicesPage extends StatelessWidget {
  const TrustedDevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return KatchiPage(
      title: 'Appareils de confiance',
      onBack: () => context.pop(),
      backOnWide: true,
      children: const [
        FeatureNotice(
          feature: KatchiFeature.trustedDevices,
          message:
              'L’ajout d’appareils de confiance n’est pas encore disponible '
              'dans cette version.',
        ),
        KatchiCard(
          child: EmptyState(
            icon: Icons.verified_user_outlined,
            title: 'Aucun appareil de confiance',
            message: 'Les appareils que vous aurez approuvés seront ici.',
          ),
        ),
      ],
    );
  }
}
