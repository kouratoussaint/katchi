import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../groups/group_share_state.dart';
import '../groups/group_share_view.dart';
import '../history/history_row.dart';
import '../history/history_state.dart';
import '../../storage/app_library.dart';
import 'active_transfer_view.dart';
import 'received_apps_state.dart';
import 'result_view.dart';
import 'transfers_state.dart';

/// Le partage en cours, puis son résultat, sinon la liste des partages.
class TransfersPage extends ConsumerWidget {
  const TransfersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(activeTransferProvider);
    final last = ref.watch(lastResultProvider);
    final seen = ref.watch(seenResultProvider);
    final share = ref.watch(groupShareProvider);
    final (key, view) = active != null
        ? (
            'partage',
            ActiveTransferView(
              transfer: active,
              actions: ref.watch(transferActionsProvider),
            ),
          )
        : last != null && !identical(last, seen)
        ? (
            'résultat',
            ResultView(
              result: last,
              actions: ref.watch(transferActionsProvider),
            ),
          )
        : share != null
        ? ('groupe', GroupShareView(share: share))
        : ('liste', const _Shares());
    if (MediaQuery.disableAnimationsOf(context)) return view;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      reverseDuration: const Duration(milliseconds: 420),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          // Seul l'écran qui entre est balayé ; l'autre reste dessous.
          final entering = animation.status != AnimationStatus.reverse;
          final running = entering && !animation.isCompleted;
          return ClipPath(
            clipper: running
                ? SweepClipper(Curves.easeInOutCubic.transform(animation.value))
                : null,
            clipBehavior: running ? Clip.antiAlias : Clip.none,
            child: child,
          );
        },
      ),
      child: KeyedSubtree(key: ValueKey(key), child: view),
    );
  }
}

/// Partages passés, regroupés par jour. La liste ne quitte pas l'appareil.
class _Shares extends ConsumerWidget {
  const _Shares();

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmAction(
      context,
      title: 'Effacer la liste\u00A0?',
      message: 'Vos fichiers restent sur votre appareil.',
      confirmLabel: 'Effacer',
      cancelLabel: 'Garder',
    );
    if (!confirmed) return;
    ref.read(playSoundProvider)(KatchiSound.unpick);
    ref.read(clearHistoryProvider)();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)();
    final days = <String, List<TransferRecord>>{};
    for (final record in ref.watch(historyProvider)) {
      (days[formatDay(record.finishedAt, now: now)] ??= []).add(record);
    }
    return KatchiPage(
      title: AppDestination.transfers.label,
      action: days.isEmpty
          ? null
          : HeaderButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Effacer la liste',
              onPressed: () => _clear(context, ref),
            ),
      children: [
        if (ref.watch(receivedAppsProvider).value case final apps?
            when apps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: KatchiCard(
              padding: EdgeInsets.zero,
              child: KatchiLinkTile(
                icon: Icons.widgets_rounded,
                title: 'Applications reçues',
                subtitle: switch (apps
                    .where((app) => app.state != AppState.installed)
                    .length) {
                  0 => 'Toutes installées',
                  final waiting => '$waiting à installer',
                },
                onTap: () => context.go(AppRoutes.receivedApps),
              ),
            ),
          ),
        for (final MapEntry(key: day, value: records) in days.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Section(
              title: day,
              child: RowList(
                children: [
                  for (final record in records)
                    HistoryRow(
                      record: record,
                      onTap: switch (record.id) {
                        null => null,
                        final id => () => context.go(AppRoutes.share(id)),
                      },
                    ),
                ],
              ),
            ),
          ),
        if (days.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 24),
            child: Moment(
              pose: TchiPose.sleep,
              title: 'Rien ici pour l’instant',
              message:
                  'Vos partages s’afficheront ici, sur cet appareil '
                  'seulement.',
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: MaxWidth(
              460,
              child: const TchiGuide(
                pose: TchiPose.idle,
                text: 'Je garde la trace de vos partages.',
                size: 92,
              ),
            ),
          ),
      ],
    );
  }
}
