import 'package:material_ui/material_ui.dart';

import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';

class HistoryView extends StatelessWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: context.pageMargin,
        vertical: 18,
      ),
      children: const [
        FeatureNotice(
          feature: KatchiFeature.history,
          message:
              'L’historique n’est pas encore disponible dans cette version.',
        ),
        KatchiCard(
          child: EmptyState(
            icon: Icons.history_rounded,
            title: 'Historique vide',
            message: 'L’historique restera uniquement sur cet appareil.',
          ),
        ),
      ],
    );
  }
}
