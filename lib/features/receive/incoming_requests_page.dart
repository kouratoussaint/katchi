import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/feature_availability.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';
import 'receive_state.dart';

class IncomingRequestsPage extends ConsumerWidget {
  const IncomingRequestsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(incomingRequestsProvider);
    final actions = ref.watch(receiveActionsProvider);
    return KatchiPage(
      title: 'Demandes entrantes',
      onBack: () => context.go(AppDestination.receive.path),
      backOnWide: true,
      children: [
        const FeatureNotice(
          feature: KatchiFeature.receiving,
          message:
              'La réception de fichiers n’est pas encore disponible dans '
              'cette version.',
        ),
        if (requests.isEmpty)
          const KatchiCard(
            child: EmptyState(
              icon: Icons.move_to_inbox_rounded,
              title: 'Aucune demande en attente',
              message:
                  'Vous devrez accepter chaque demande avant qu’un fichier '
                  'ne soit reçu.',
            ),
          ),
        for (final request in requests)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _RequestCard(request: request, actions: actions),
          ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.actions});

  final IncomingRequest request;
  final ReceiveActions? actions;

  static const _previewCount = 3;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final IncomingRequest(:sender, :items) = request;
    final hidden = items.length - _previewCount;
    return KatchiCard(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: KatchiRow(
              icon: deviceIcon(sender.platform),
              color: KatchiColors.blue,
              title: '${sender.name} veut vous envoyer',
              subtitle:
                  '${items.length} ${items.length < 2 ? 'élément' : 'éléments'}'
                  ' • ${formatBytes(totalBytes(items))}',
            ),
          ),
          const Divider(height: 12, color: KatchiColors.border),
          for (final item in items.take(_previewCount)) FileRow(item: item),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(68, 4, 16, 4),
              child: Text(
                'et $hidden ${hidden == 1 ? 'autre' : 'autres'}',
                style: textTheme.bodySmall,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: ButtonPair(
              first: OutlinedButton(
                onPressed: switch (actions?.refuse) {
                  null => null,
                  final refuse => () => refuse(request),
                },
                child: const Text('Refuser'),
              ),
              second: FilledButton(
                onPressed: switch (actions?.accept) {
                  null => null,
                  final accept => () => accept(request),
                },
                child: const Text('Accepter'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
