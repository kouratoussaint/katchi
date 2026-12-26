import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';

class HistoryRow extends StatelessWidget {
  const HistoryRow({super.key, required this.record, this.now, this.onTap});

  /// Ouvre le détail.
  final VoidCallback? onTap;

  final TransferRecord record;

  /// Pour écrire le jour, quand la ligne n'est pas déjà rangée par jour.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final TransferRecord(:direction, :outcome, :peerName) = record;
    final sent = direction == TransferDirection.send;
    final palette = context.palette;
    final title = switch (outcome) {
      TransferOutcome.completed =>
        sent ? 'Envoyé à $peerName' : 'Reçu de $peerName',
      TransferOutcome.cancelled => 'Arrêté avec $peerName',
      TransferOutcome.refused =>
        sent ? '$peerName n’a pas accepté' : 'Refusé, de $peerName',
      TransferOutcome.failed => 'Pas abouti avec $peerName',
    };
    final done = outcome == TransferOutcome.completed;
    final when = switch (now) {
      null => formatTime(record.finishedAt),
      final now => formatDay(record.finishedAt, now: now).toLowerCase(),
    };
    return MergeSemantics(
      child: KatchiRow(
        onTap: onTap,
        trailing: onTap == null
            ? null
            : Icon(Icons.chevron_right_rounded, color: palette.soft),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: !done
                ? palette.tint
                : sent
                ? KatchiColors.blue
                : KatchiColors.orange,
            borderRadius: const BorderRadius.all(Radius.circular(13)),
          ),
          child: Icon(
            !done
                ? Icons.close_rounded
                : sent
                ? Icons.north_east_rounded
                : Icons.south_west_rounded,
            size: 21,
            color: !done
                ? palette.ink
                : sent
                ? KatchiColors.white
                : KatchiColors.night,
          ),
        ),
        title: title,
        subtitle:
            '${record.isPartial ? keptCount(record) : formatFileCount(record.fileCount)}, '
            '${formatBytes(record.bytes)}, $when',
      ),
    );
  }
}
