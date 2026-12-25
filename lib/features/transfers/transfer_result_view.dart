import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';
import 'transfers_state.dart';

/// Résultat du dernier transfert : réussi, annulé, refusé ou en échec.
class TransferResultView extends StatelessWidget {
  const TransferResultView({
    super.key,
    required this.result,
    required this.actions,
  });

  final TransferRecord result;
  final TransferActions? actions;

  @override
  Widget build(BuildContext context) {
    final received = result.direction == TransferDirection.receive;
    final summary =
        '${formatFileCount(result.fileCount)}, ${formatBytes(result.bytes)}';
    final plural = result.fileCount < 2 ? '' : 's';
    final retry = actions?.retry;
    final open = actions?.openReceivedFiles;

    final (icon, tone, title, message) = switch (result.outcome) {
      TransferOutcome.completed => (
        Icons.check_circle_rounded,
        StateTone.success,
        'Transfert terminé',
        received
            ? '$summary, reçu$plural et vérifié$plural. '
                  'Expéditeur : ${result.peerName}.'
                  '${result.savedIn == null ? '' : ' Emplacement : ${result.savedIn}.'}'
            : '$summary, envoyé$plural et vérifié$plural. '
                  'Destinataire : ${result.peerName}.',
      ),
      TransferOutcome.cancelled => (
        Icons.cancel_outlined,
        StateTone.neutral,
        'Transfert annulé',
        'Le transfert avec ${result.peerName} a été arrêté avant la fin.',
      ),
      TransferOutcome.refused => (
        Icons.block_rounded,
        StateTone.neutral,
        'Demande refusée',
        '${result.peerName} n’a pas accepté la demande. Rien n’a été envoyé.',
      ),
      TransferOutcome.failed => (
        Icons.error_outline_rounded,
        StateTone.danger,
        'Échec du transfert',
        (result.failure ?? TransferFailure.unknown).message,
      ),
    };

    return KatchiCard(
      child: Semantics(
        liveRegion: true,
        child: EmptyState(
          icon: icon,
          tone: tone,
          title: title,
          message: switch (result.duration) {
            final duration? when result.outcome == TransferOutcome.completed =>
              '$message Durée : ${formatDuration(duration)}.',
            _ => message,
          },
          action: switch (result.outcome) {
            TransferOutcome.completed when received && open != null =>
              FilledButton.icon(
                onPressed: open,
                icon: const Icon(Icons.folder_open_rounded, size: 20),
                label: const Text('Voir les fichiers'),
              ),
            TransferOutcome.failed when retry != null => FilledButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh_rounded, size: 20),
              label: const Text('Réessayer'),
            ),
            _ => null,
          },
        ),
      ),
    );
  }
}
