import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../devices/local_device.dart';
import '../send/file_thumb.dart';
import 'transfers_page.dart';
import 'transfers_state.dart';

/// Partage en cours. Tout ce qui est affiché vient des mesures du transfert.
class ActiveTransferView extends ConsumerWidget {
  const ActiveTransferView({
    super.key,
    required this.transfer,
    required this.actions,
  });

  final ActiveTransfer transfer;
  final TransferActions? actions;

  bool get _sending => transfer.direction == TransferDirection.send;

  Future<void> _stop(BuildContext context, TransferActions actions) async {
    final confirmed = await confirmAction(
      context,
      title: 'Arrêter le partage\u00A0?',
      message: 'Les fichiers pas encore finis ne seront pas gardés.',
      confirmLabel: 'Arrêter',
      cancelLabel: 'Continuer',
    );
    if (confirmed) actions.cancel();
  }

  /// Part reçue de chaque élément : ils partent l'un après l'autre.
  List<double> _shares() {
    var before = 0;
    return [
      for (final item in transfer.items)
        () {
          final done = transfer.transferredBytes - before;
          before += item.bytes;
          if (item.bytes == 0) return done > 0 ? 1.0 : 0.0;
          return (done / item.bytes).clamp(0.0, 1.0);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final side = context.pageMargin;
    final actions = this.actions;
    final peer = transfer.peer;
    final status = transfer.status;
    final stop = SoftButton(
      icon: Icons.close_rounded,
      label: 'Arrêter',
      onPressed: actions == null ? null : () => _stop(context, actions),
    );

    if (status == TransferStatus.waitingForApproval) {
      return KatchiPage.fill(
        title: 'Presque parti',
        flood: KatchiPalette.send,
        body: FillOrScroll(
          padding: EdgeInsets.fromLTRB(side, 0, side, 16),
          children: [
            Expanded(
              child: Moment(
                pose: TchiPose.wait,
                size: 168,
                title: 'On demande à ${peer.name}…',
                message:
                    '${formatBytes(transfer.totalBytes)} à envoyer. Ça part '
                    'dès que c’est accepté.',
              ),
            ),
            Center(
              child: MaxWidth(
                420,
                child: SizedBox(
                  width: double.infinity,
                  child: SoftButton(
                    label: 'Annuler',
                    onPressed: actions?.cancel,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final running = status == TransferStatus.running;
    final verifying = status == TransferStatus.verifying;
    final shares = _shares();
    final finished = shares.where((share) => share >= 1).length;
    final me = (
      deviceIcon(ref.watch(devicePlatformProvider)),
      ref.watch(deviceNameProvider) ?? 'Cet appareil',
    );
    final other = (deviceIcon(peer.platform), peer.name);
    final color = _sending ? KatchiColors.blue : KatchiColors.orange;
    final title = switch (status) {
      TransferStatus.paused => 'En pause',
      TransferStatus.interrupted => 'Ça va reprendre',
      TransferStatus.verifying => 'Dernière vérification',
      _ => _sending ? 'Envoi à ${peer.name}' : 'Réception de ${peer.name}',
    };
    final note = switch (status) {
      TransferStatus.interrupted =>
        'Je ne vois plus ${peer.name}. Gardez les deux appareils proches, '
            'KATCHI ouvert : ça reprend tout seul pendant 10 minutes, sans rien '
            'perdre.',
      TransferStatus.verifying => 'Je regarde si tout est bien arrivé…',
      _ => null,
    };
    final stats = [
      Stat(
        label: 'Vitesse',
        value: switch (transfer.bytesPerSecond) {
          final speed? when running => formatSpeed(speed),
          _ => running ? '…' : '–',
        },
      ),
      Stat(
        label: 'Reste',
        value: switch (transfer.remaining) {
          final remaining? when running => formatDuration(remaining),
          _ => running ? '…' : '–',
        },
      ),
      Stat(label: 'Fichiers', value: '$finished sur ${shares.length}'),
    ];
    final primary = switch (status) {
      TransferStatus.running when actions?.pause != null => SoftButton(
        icon: Icons.pause_rounded,
        label: 'Pause',
        onPressed: actions!.pause,
      ),
      TransferStatus.paused when actions?.resume != null => FilledButton.icon(
        icon: const Icon(Icons.play_arrow_rounded, size: 21),
        label: const Text('Reprendre'),
        onPressed: actions!.resume,
      ),
      _ => null,
    };

    return KatchiPage.fill(
      title: title,
      action: const ShowListButton(),
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TransferTrack(
                          value: transfer.progress,
                          amount:
                              '${formatBytes(transfer.transferredBytes)} sur '
                              '${formatBytes(transfer.totalBytes)}',
                          pose: switch (status) {
                            TransferStatus.paused => TchiPose.sleep,
                            TransferStatus.interrupted => TchiPose.seek,
                            TransferStatus.verifying => TchiPose.think,
                            _ => TchiPose.fly,
                          },
                          moving: running || verifying,
                          color: color,
                          from: _sending ? me : other,
                          to: _sending ? other : me,
                        ),
                        if (note != null) ...[
                          const SizedBox(height: 14),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              note,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyLarge,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        if (MediaQuery.textScalerOf(context).scale(1) >= 1.25)
                          Wrap(spacing: 28, runSpacing: 8, children: stats)
                        else
                          Row(
                            children: [
                              for (final stat in stats) Expanded(child: stat),
                            ],
                          ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
                SliverSurface(
                  side: side,
                  sliver: SliverList.separated(
                    itemCount: shares.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: palette.line),
                    itemBuilder: (_, i) => _ItemRow(
                      item: transfer.items[i],
                      share: shares[i],
                      color: color,
                      // Un nom reçu ne doit jamais ouvrir un fichier d'ici.
                      preview: _sending,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(side, 10, side, 12),
            child: MaxWidth(
              420,
              child: SizedBox(
                width: double.infinity,
                child: primary == null
                    ? stop
                    : ButtonPair(first: primary, second: stop),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.item,
    required this.share,
    required this.color,
    required this.preview,
  });

  final FileItem item;
  final double share;
  final Color color;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          IconTile(
            bare: true,
            child: preview
                ? SizedBox.expand(
                    child: FileThumb(
                      item: item,
                      iconSize: 31,
                      background: Colors.transparent,
                    ),
                  )
                : DrawnIcon(fileIcon(item.kind), size: 31),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall,
                ),
                const SizedBox(height: 5),
                ProgressBar(
                  value: share,
                  label: 'Avancement de ${item.name}',
                  color: color,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (share >= 1)
            Icon(
              Icons.check_circle_rounded,
              color: context.palette.accent,
              size: 21,
              semanticLabel: 'Arrivé',
            )
          else
            Text(
              formatBytes(item.bytes),
              style: textTheme.bodySmall?.copyWith(color: context.palette.soft),
            ),
        ],
      ),
    );
  }
}
