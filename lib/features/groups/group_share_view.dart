import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../devices/local_device.dart';
import '../transfers/transfers_page.dart';
import 'group_share_state.dart';

/// Partage avec un groupe : l'ensemble, puis chacun.
class GroupShareView extends ConsumerWidget {
  const GroupShareView({super.key, required this.share});

  final GroupShare share;

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    final waiting = share.count(MemberStage.absent);
    final confirmed = await confirmAction(
      context,
      title: 'Arrêter le partage\u00A0?',
      message: share.isActive
          ? 'Ceux qui n’ont pas tout reçu devront attendre un nouvel envoi.'
          : waiting > 0
          ? 'Les absents ne recevront rien. Il faudra refaire un partage pour '
                'eux.'
          : 'Ceux qui n’ont pas encore répondu ne recevront rien.',
      confirmLabel: 'Arrêter',
      cancelLabel: 'Continuer',
    );
    if (confirmed) await ref.read(groupShareActionsProvider).close();
  }

  static String _people(int count) =>
      count < 2 ? '$count appareil' : '$count appareils';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final side = context.pageMargin;
    final actions = ref.watch(groupShareActionsProvider);
    final done = share.count(MemberStage.done);
    final total = share.members.length;
    final asked = share.count(MemberStage.asked);
    final receiving = share.count(MemberStage.receiving);
    final absent = share.count(MemberStage.absent);
    final over = share.isOver;
    final note = switch (null) {
      _ when over => null,
      _ when receiving > 0 => null,
      _ when share.count(MemberStage.interrupted) > 0 =>
        'Je ne vois plus tout le monde. Restez proches, ça reprend tout seul.',
      _ when asked > 0 => 'Chacun voit la demande sur son écran.',
      _ when absent > 0 =>
        'J’attends ${absent < 2 ? 'le dernier' : 'les absents'}. Gardez '
            'KATCHI ouvert\u00A0: ça partira dès '
            '${absent < 2 ? 'son arrivée' : 'leur arrivée'}.',
      _ => null,
    };
    final header = over
        ? Moment(
            pose: share.isComplete
                ? TchiPose.cheer
                : done > 0
                ? TchiPose.yes
                : TchiPose.sad,
            size: context.isShort ? 104 : 136,
            title: share.isComplete
                ? 'Tout le monde a tout reçu\u00A0!'
                : done == 0
                ? 'Personne n’a reçu les fichiers'
                : 'Partage terminé',
            message: share.isComplete
                ? '${_elements(share)}, chez ${_people(total)}.'
                : done == 0
                ? 'Vous pouvez relancer la demande à chacun.'
                : '$done sur $total ont tout reçu.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TransferTrack(
                value: share.progress,
                amount: '$done sur $total ont tout reçu',
                pose: receiving > 0
                    ? TchiPose.fly
                    : asked > 0
                    ? TchiPose.wait
                    : TchiPose.seek,
                moving: receiving > 0,
                color: KatchiColors.blue,
                from: (
                  deviceIcon(ref.watch(devicePlatformProvider)),
                  ref.watch(deviceNameProvider) ?? 'Cet appareil',
                ),
                to: (KatchiIcon.telephone, share.group.name),
              ),
              if (note != null) ...[
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    note,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],
          );

    return KatchiPage.fill(
      title: over ? share.group.name : 'Partage avec ${share.group.name}',
      action: over ? null : const ShowListButton(),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: side),
              children: [
                header,
                KatchiCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  child: RowList(
                    children: [
                      for (final member in share.members)
                        _MemberRow(
                          member: member,
                          totalBytes: share.totalBytes,
                          onRetry: () => actions.retry(member.device),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(side, 10, side, 12),
            child: MaxWidth(
              420,
              child: SizedBox(
                width: double.infinity,
                child: over
                    ? FilledButton(
                        onPressed: actions.close,
                        child: const Text('Terminé'),
                      )
                    : SoftButton(
                        icon: Icons.close_rounded,
                        label: 'Arrêter le partage',
                        onPressed: () => _stop(context, ref),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _elements(GroupShare share) {
    final count = share.items.length;
    return '$count ${count < 2 ? 'élément' : 'éléments'}, '
        '${formatBytes(share.totalBytes)}';
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.totalBytes,
    required this.onRetry,
  });

  final MemberProgress member;
  final int totalBytes;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final MemberProgress(:device, :stage, :bytes) = member;
    final share = totalBytes == 0 ? 0.0 : (bytes / totalBytes).clamp(0.0, 1.0);
    final text = switch (stage) {
      MemberStage.absent => 'Pas encore là, ou occupé',
      MemberStage.asked => 'J’attends sa réponse',
      MemberStage.receiving => formatPercent(share),
      MemberStage.interrupted => 'Perdu de vue, ça va reprendre',
      MemberStage.done => 'A tout reçu',
      MemberStage.refused => 'N’a pas accepté',
      MemberStage.silent => 'N’a pas répondu',
      MemberStage.stopped => 'A arrêté la réception',
      MemberStage.failed => switch (member.failure) {
        TransferFailure.notEnoughSpace => 'N’a plus assez de place',
        TransferFailure.notPaired => 'N’est plus dans le groupe',
        TransferFailure.sourceChanged => 'Un fichier a changé pendant l’envoi',
        _ => 'Ça n’a pas marché',
      },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            DeviceBadge(name: device.name, platform: device.platform, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    text,
                    style: textTheme.bodySmall?.copyWith(color: palette.soft),
                  ),
                  if (stage.isActive) ...[
                    const SizedBox(height: 5),
                    ProgressBar(
                      value: share,
                      label: 'Avancement chez ${device.name}',
                      color: stage == MemberStage.receiving
                          ? KatchiColors.blue
                          : palette.soft,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (stage == MemberStage.done)
              Icon(
                Icons.check_circle_rounded,
                color: palette.accent,
                size: 22,
                semanticLabel: 'Arrivé',
              )
            else if (stage.isOver)
              TextButton(
                onPressed: onRetry,
                child: Text(
                  'Relancer',
                  semanticsLabel: 'Relancer ${device.name}',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
