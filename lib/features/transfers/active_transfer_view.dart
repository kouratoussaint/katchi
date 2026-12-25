import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';
import 'transfers_state.dart';

/// Transfert en cours : anneau sur mobile, barre sur ordinateur.
class ActiveTransferView extends StatelessWidget {
  const ActiveTransferView({
    super.key,
    required this.transfer,
    required this.actions,
  });

  final ActiveTransfer transfer;
  final TransferActions? actions;

  bool get _sending => transfer.direction == TransferDirection.send;

  String get _statusLabel => switch (transfer.status) {
    TransferStatus.waitingForApproval =>
      'En attente de l’accord de ${transfer.peer.name}',
    TransferStatus.running =>
      'Transfert ${_sending ? 'vers' : 'depuis'} : ${transfer.peer.name}',
    TransferStatus.paused => 'Transfert en pause',
    TransferStatus.interrupted => 'Connexion perdue, reprise automatique…',
    TransferStatus.verifying => 'Vérification des fichiers',
  };

  Future<void> _cancel(BuildContext context, TransferActions actions) async {
    final confirmed = await confirmAction(
      context,
      title: 'Annuler le transfert ?',
      message:
          'Les fichiers incomplets seront supprimés de l’appareil '
          'destinataire.',
      confirmLabel: 'Annuler le transfert',
      cancelLabel: 'Poursuivre',
    );
    if (confirmed) actions.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final wide = context.isWide;
    final waiting = transfer.status == TransferStatus.waitingForApproval;
    final running = transfer.status == TransferStatus.running;
    final actions = this.actions;
    final item = transfer.currentItem;

    final here = switch (Theme.of(context).platform) {
      TargetPlatform.android || TargetPlatform.iOS => Icons.smartphone_rounded,
      _ => Icons.laptop_rounded,
    };
    final peer = deviceIcon(transfer.peer.platform);

    final stats = [
      StatCard(
        icon: Icons.bolt_rounded,
        color: KatchiColors.orange,
        value: running
            ? switch (transfer.bytesPerSecond) {
                null => 'Calcul…',
                final speed => formatSpeed(speed),
              }
            : '–',
        label: 'Vitesse',
      ),
      StatCard(
        icon: Icons.schedule_rounded,
        value: running
            ? switch (transfer.remaining) {
                null => 'Calcul…',
                final remaining => formatDuration(remaining),
              }
            : '–',
        label: 'Temps restant',
      ),
      if (wide)
        StatCard(
          icon: Icons.file_copy_outlined,
          value: '${transfer.items.length}',
          label: transfer.items.length < 2 ? 'Élément' : 'Éléments',
        ),
    ];

    final primary = switch (transfer.status) {
      TransferStatus.running when actions?.pause != null => TintedButton(
        icon: Icons.pause_rounded,
        label: 'Pause',
        onPressed: actions!.pause,
      ),
      TransferStatus.paused when actions?.resume != null => TintedButton(
        icon: Icons.play_arrow_rounded,
        label: 'Reprendre',
        onPressed: actions!.resume,
      ),
      _ => null,
    };
    final cancel = TintedButton(
      icon: Icons.close_rounded,
      label: 'Annuler',
      danger: true,
      onPressed: actions == null ? null : () => _cancel(context, actions),
    );

    return Column(
      children: [
        TransferIllustration(
          from: _sending ? here : peer,
          to: _sending ? peer : here,
        ),
        const SizedBox(height: 18),
        if (waiting)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: SizedBox.square(
              dimension: 48,
              child: CircularProgressIndicator(semanticsLabel: 'En attente'),
            ),
          )
        else if (wide) ...[
          ExcludeSemantics(
            child: Text(
              formatPercent(transfer.progress),
              style: textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 10),
          ProgressBar(value: transfer.progress, label: 'Progression totale'),
        ] else
          ProgressRing(value: transfer.progress, label: 'Progression totale'),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _statusLabel,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          waiting
              ? formatBytes(transfer.totalBytes)
              : '${formatBytes(transfer.transferredBytes)} / '
                    '${formatBytes(transfer.totalBytes)}',
          style: textTheme.bodyLarge,
        ),
        if (!waiting) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              for (final (index, stat) in stats.indexed) ...[
                if (index > 0) const SizedBox(width: 12),
                Expanded(child: stat),
              ],
            ],
          ),
        ],
        if (transfer.status == TransferStatus.interrupted) ...[
          const SizedBox(height: 12),
          Text(
            'Ce qui est déjà arrivé est conservé. Remettez les deux appareils '
            'sur le même réseau, avec KATCHI ouvert, dans les 10 minutes.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
        ],
        if (!waiting && item != null) ...[
          const SizedBox(height: 12),
          KatchiCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                FileRow(item: item),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: ProgressBar(
                    value: transfer.currentItemProgress,
                    label: 'Progression de ${item.name}',
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (primary == null)
          SizedBox(width: wide ? null : double.infinity, child: cancel)
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ButtonPair(first: primary, second: cancel),
          ),
      ],
    );
  }
}
