import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'history_state.dart';

/// Historique local, regroupé par jour.
class HistoryView extends ConsumerWidget {
  const HistoryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final days = <String, List<TransferRecord>>{};
    for (final record in ref.watch(historyProvider)) {
      (days[formatDay(record.finishedAt, now: now)] ??= []).add(record);
    }
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: context.pageMargin,
        vertical: 18,
      ),
      children: [
        if (days.isEmpty)
          const KatchiCard(
            child: EmptyState(
              icon: Icons.history_rounded,
              title: 'Historique vide',
              message: 'L’historique restera uniquement sur cet appareil.',
            ),
          ),
        for (final MapEntry(key: day, value: records) in days.entries) ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Semantics(
              header: true,
              child: Text(day, style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          KatchiCard(
            padding: EdgeInsets.zero,
            child: RowList(
              children: [for (final record in records) _HistoryRow(record)],
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (days.isNotEmpty)
          Center(
            child: TextButton.icon(
              onPressed: () async {
                final confirmed = await confirmAction(
                  context,
                  title: 'Effacer l’historique ?',
                  message:
                      'La liste sera vidée sur cet appareil. Les fichiers '
                      'reçus ne sont pas touchés.',
                  confirmLabel: 'Effacer',
                  cancelLabel: 'Conserver',
                );
                if (confirmed) ref.read(clearHistoryProvider)();
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              label: const Text('Effacer l’historique'),
            ),
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow(this.record);

  final TransferRecord record;

  @override
  Widget build(BuildContext context) {
    final sent = record.direction == TransferDirection.send;
    final (label, icon, color) = switch (record.outcome) {
      TransferOutcome.completed => (
        sent ? 'Envoyé' : 'Reçu',
        Icons.check_circle_rounded,
        KatchiColors.success,
      ),
      TransferOutcome.cancelled => (
        'Annulé',
        Icons.cancel_outlined,
        KatchiColors.nightMuted,
      ),
      TransferOutcome.refused => (
        'Refusé',
        Icons.block_rounded,
        KatchiColors.nightMuted,
      ),
      TransferOutcome.failed => (
        'Échec',
        Icons.error_outline_rounded,
        KatchiColors.danger,
      ),
    };
    return MergeSemantics(
      child: KatchiRow(
        icon: sent ? Icons.north_east_rounded : Icons.south_west_rounded,
        color: sent ? KatchiColors.blue : KatchiColors.orange,
        title: '${sent ? 'Vers' : 'Depuis'} ${record.peerName}',
        subtitle:
            '$label • ${formatFileCount(record.fileCount)} • '
            '${formatBytes(record.bytes)} • ${formatTime(record.finishedAt)}',
        trailing: Icon(icon, color: color, size: 20),
      ),
    );
  }
}
