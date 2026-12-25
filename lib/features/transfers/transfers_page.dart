import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import '../history/history_view.dart';
import 'active_transfer_view.dart';
import 'transfer_result_view.dart';
import 'transfers_state.dart';

/// Onglet ouvert à l'arrivée sur « Transferts ».
enum TransfersTab { active, finished, history }

final initialTransfersTabProvider = Provider<TransfersTab>(
  (ref) => TransfersTab.active,
);

/// Transferts en cours, terminés et historique local.
class TransfersPage extends ConsumerWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return KatchiPage.fill(
      title: 'Transferts',
      body: DefaultTabController(
        length: TransfersTab.values.length,
        initialIndex: ref.watch(initialTransfersTabProvider).index,
        child: _TabFollower(
          child: Column(
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
                child: const TabBar(
                  labelPadding: EdgeInsets.symmetric(horizontal: 4),
                  tabs: [
                    Tab(text: 'En cours'),
                    Tab(text: 'Terminés'),
                    Tab(text: 'Historique'),
                  ],
                ),
              ),
              const Expanded(
                child: TabBarView(
                  children: [_ActiveTab(), _FinishedTab(), HistoryView()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ouvre « En cours » au départ d'un transfert, « Terminés » à sa fin.
class _TabFollower extends ConsumerWidget {
  const _TabFollower({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(activeTransferProvider, (before, now) {
      if ((before == null) == (now == null)) return;
      DefaultTabController.of(context).animateTo(
        (now == null ? TransfersTab.finished : TransfersTab.active).index,
      );
    });
    return child;
  }
}

class _TabContent extends StatelessWidget {
  const _TabContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: context.pageMargin,
        vertical: 18,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [child],
      ),
    );
  }
}

class _ActiveTab extends ConsumerWidget {
  const _ActiveTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transfer = ref.watch(activeTransferProvider);
    return _TabContent(
      child: transfer == null
          ? const KatchiCard(
              child: EmptyState(
                illustration: TransferIllustration(),
                title: 'Aucun transfert en cours',
                message:
                    'La progression, la vitesse et le temps restant seront '
                    'affichés ici pendant un transfert.',
              ),
            )
          : ActiveTransferView(
              transfer: transfer,
              actions: ref.watch(transferActionsProvider),
            ),
    );
  }
}

class _FinishedTab extends ConsumerWidget {
  const _FinishedTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(lastResultProvider);
    return _TabContent(
      child: result == null
          ? const KatchiCard(
              child: EmptyState(
                icon: Icons.task_alt_rounded,
                title: 'Aucun transfert terminé',
                message:
                    'Un transfert sera marqué terminé après vérification des '
                    'fichiers reçus.',
              ),
            )
          : TransferResultView(
              result: result,
              actions: ref.watch(transferActionsProvider),
            ),
    );
  }
}
