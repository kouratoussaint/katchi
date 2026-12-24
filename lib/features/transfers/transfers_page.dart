import 'package:material_ui/material_ui.dart';

import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';
import '../history/history_view.dart';

/// Transferts en cours, terminés et historique local.
class TransfersPage extends StatelessWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return KatchiPage.fill(
      title: 'Transferts',
      body: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
              child: const TabBar(
                tabs: [
                  Tab(text: 'En cours'),
                  Tab(text: 'Terminés'),
                  Tab(text: 'Historique'),
                ],
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [_ActiveView(), _CompletedView(), HistoryView()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _transferNotice = FeatureNotice(
  feature: KatchiFeature.transfer,
  message:
      'Le transfert de fichiers n’est pas encore disponible dans cette '
      'version.',
);

class _ActiveView extends StatelessWidget {
  const _ActiveView();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: context.pageMargin,
        vertical: 18,
      ),
      children: const [
        _transferNotice,
        KatchiCard(
          child: EmptyState(
            illustration: TransferIllustration(),
            title: 'Aucun transfert en cours',
            message:
                'La progression, la vitesse et le temps restant seront '
                'affichés ici pendant un transfert.',
          ),
        ),
      ],
    );
  }
}

class _CompletedView extends StatelessWidget {
  const _CompletedView();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: context.pageMargin,
        vertical: 18,
      ),
      children: const [
        _transferNotice,
        KatchiCard(
          child: EmptyState(
            icon: Icons.task_alt_rounded,
            title: 'Aucun transfert terminé',
            message:
                'Un transfert sera marqué terminé après vérification des '
                'fichiers reçus.',
          ),
        ),
      ],
    );
  }
}
