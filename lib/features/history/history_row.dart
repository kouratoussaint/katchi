import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';

/// Partage passé : reçu en vert, envoyé en bleu.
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
    final title = sent ? 'Envoyé à $peerName' : 'Reçu de $peerName';
    final done = outcome == TransferOutcome.completed;
    final when = switch (now) {
      null => formatTime(record.finishedAt),
      final now => formatDay(record.finishedAt, now: now).toLowerCase(),
    };
    // Rien n'est arrivé : dire « envoyé » ou « reçu » serait faux.
    final honest = switch (outcome) {
      TransferOutcome.completed => title,
      _ when sent => 'Envoi à $peerName',
      _ => 'Réception de $peerName',
    };
    return PartRow(
      onTap: onTap,
      icon: !done
          ? Icons.close_rounded
          : sent
          ? Icons.arrow_upward_rounded
          : Icons.arrow_downward_rounded,
      color: !done
          ? palette.soft
          : sent
          ? palette.accent
          : palette.good,
      background: done && !sent ? palette.goodTint : palette.tint,
      title: honest,
      subtitle:
          '${record.isPartial ? keptCount(record) : formatFileCount(record.fileCount)}, '
          '${formatBytes(record.bytes)}, $when',
      trailing: StatusChip(switch (outcome) {
        TransferOutcome.completed => 'Terminé',
        TransferOutcome.cancelled => 'Arrêté',
        TransferOutcome.refused => 'Refusé',
        TransferOutcome.failed => 'Pas abouti',
      }, good: done),
    );
  }
}

/// Ligne d'un partage, en carte.
class PartRow extends StatelessWidget {
  const PartRow({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Très agrandi, le nom a besoin de toute la largeur.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Surface(
        child: MergeSemantics(
          child: KatchiRow(
            padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
            onTap: onTap,
            leading: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: background,
                borderRadius: const BorderRadius.all(Radius.circular(14)),
              ),
              child: Icon(icon, size: 22, color: color),
            ),
            title: title,
            subtitle: subtitle,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!large) ?trailing,
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: context.palette.soft,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
