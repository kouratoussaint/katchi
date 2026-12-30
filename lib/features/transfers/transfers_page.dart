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
    final watching = ref.watch(watchingProvider);
    final (key, view) = !watching && (active != null || share != null)
        ? ('liste', const _Shares())
        : active != null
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

/// Vrai si le partage en cours occupe l'écran ; faux si la personne a préféré
/// la liste. Un nouveau partage se montre toujours.
class Watching extends Notifier<bool> {
  @override
  bool build() {
    ref
      ..listen(activeTransferProvider, (before, now) {
        if (before == null || now == null) state = true;
      })
      ..listen(groupShareProvider, (before, now) {
        if (before == null || now == null) state = true;
      });
    return true;
  }

  void show({required bool list}) => state = !list;
}

final watchingProvider = NotifierProvider<Watching, bool>(Watching.new);

/// Partages montrés dans la liste.
enum ShareFilter {
  all('Tous', null),
  received('Reçus', Icons.arrow_downward_rounded),
  sent('Envoyés', Icons.arrow_upward_rounded),
  active('En cours', Icons.schedule_rounded);

  const ShareFilter(this.label, this.icon);

  final String label;
  final IconData? icon;
}

class ShareFilterController extends Notifier<ShareFilter> {
  @override
  ShareFilter build() => ShareFilter.all;

  void show(ShareFilter filter) => state = filter;
}

final shareFilterProvider =
    NotifierProvider<ShareFilterController, ShareFilter>(
      ShareFilterController.new,
    );

/// Partages en cours puis passés, regroupés par jour. La liste ne quitte pas
/// l'appareil.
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
    final filter = ref.watch(shareFilterProvider);
    final history = ref.watch(historyProvider);
    final active = ref.watch(activeTransferProvider);
    final share = ref.watch(groupShareProvider);
    final side = context.pageMargin;
    final textTheme = Theme.of(context).textTheme;
    void watch() => ref.read(watchingProvider.notifier).show(list: false);

    final running = [
      if (active != null &&
          switch (filter) {
            ShareFilter.received =>
              active.direction == TransferDirection.receive,
            ShareFilter.sent => active.direction == TransferDirection.send,
            _ => true,
          })
        _Running(
          title: active.direction == TransferDirection.send
              ? 'Envoi à ${active.peer.name}'
              : 'Réception de ${active.peer.name}',
          detail:
              '${formatBytes(active.transferredBytes)} sur '
              '${formatBytes(active.totalBytes)}',
          progress: active.progress,
          onTap: watch,
        ),
      if (share != null && filter != ShareFilter.received)
        _Running(
          title: 'Partage avec ${share.group.name}',
          detail:
              '${share.count(MemberStage.done)} sur ${share.members.length} '
              'ont tout reçu',
          progress: share.progress,
          onTap: watch,
        ),
    ];
    // Titres de jours et partages, à la suite : seuls les visibles sont créés.
    final rows = <Object>[];
    String? day;
    for (final record in history) {
      final wanted = switch (filter) {
        ShareFilter.all => true,
        ShareFilter.received => record.direction == TransferDirection.receive,
        ShareFilter.sent => record.direction == TransferDirection.send,
        ShareFilter.active => false,
      };
      if (!wanted) continue;
      final its = formatDay(record.finishedAt, now: now);
      if (its != day) rows.add(day = its);
      rows.add(record);
    }
    final apps = ref.watch(receivedAppsProvider).value ?? const [];
    final empty = rows.isEmpty && running.isEmpty;

    return KatchiPage.fill(
      title: AppDestination.transfers.label,
      guide: empty
          ? null
          : TchiGuide(
              pose: running.isEmpty ? TchiPose.idle : TchiPose.fly,
              text: running.isEmpty
                  ? 'Je garde la trace de vos partages.'
                  : 'Un partage est en route. Touchez-le pour le suivre.',
              size: 72,
            ),
      action: history.isEmpty
          ? null
          : HeaderButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Effacer la liste',
              onPressed: () => _clear(context, ref),
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (history.isNotEmpty || running.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(side, 2, side, 10),
              child: Row(
                children: [
                  for (final option in ShareFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _Filter(
                        filter: option,
                        selected: option == filter,
                        onTap: () {
                          ref.read(playSoundProvider)(KatchiSound.tap);
                          ref.read(shareFilterProvider.notifier).show(option);
                        },
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                if (apps.isNotEmpty && filter == ShareFilter.all)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 0, side, 12),
                    sliver: SliverToBoxAdapter(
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
                  ),
                if (running.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: SliverList.list(children: running),
                  ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(side, 0, side, 12),
                  sliver: SliverList.builder(
                    itemCount: rows.length,
                    itemBuilder: (context, i) => switch (rows[i]) {
                      final TransferRecord record => HistoryRow(
                        record: record,
                        onTap: switch (record.id) {
                          null => null,
                          final id => () => context.go(AppRoutes.share(id)),
                        },
                      ),
                      final title => Padding(
                        padding: EdgeInsets.only(
                          top: i == 0 ? 2 : 10,
                          bottom: 8,
                        ),
                        child: Semantics(
                          header: true,
                          child: Text('$title', style: textTheme.titleMedium),
                        ),
                      ),
                    },
                  ),
                ),
                if (empty)
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: SliverToBoxAdapter(
                      child: Moment(
                        pose: TchiPose.sleep,
                        title: switch (filter) {
                          ShareFilter.all => 'Rien ici pour l’instant',
                          ShareFilter.active => 'Rien en cours',
                          ShareFilter.received => 'Rien de reçu',
                          ShareFilter.sent => 'Rien d’envoyé',
                        },
                        message:
                            'Vos partages s’afficheront ici, sur cet appareil '
                            'seulement.',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Filter extends StatelessWidget {
  const _Filter({
    required this.filter,
    required this.selected,
    required this.onTap,
  });

  final ShareFilter filter;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = selected ? KatchiColors.white : palette.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: filter.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Surface(
        radius: KatchiRadius.small,
        color: selected ? KatchiColors.blue : null,
        side: selected ? BorderSide.none : null,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 72),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (filter.icon case final icon?) ...[
                    Icon(
                      icon,
                      size: 18,
                      color: selected
                          ? color
                          : switch (filter) {
                              ShareFilter.received => palette.good,
                              ShareFilter.active => KatchiColors.orange,
                              _ => palette.accent,
                            },
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    filter.label,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Partage en cours, dans la liste.
class _Running extends StatelessWidget {
  const _Running({
    required this.title,
    required this.detail,
    required this.progress,
    required this.onTap,
  });

  final String title;
  final String detail;
  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PartRow(
    icon: Icons.sync_rounded,
    color: KatchiColors.orange,
    background: context.palette.dark
        ? context.palette.tint
        : const Color(0xFFFFEFDB),
    title: title,
    subtitle: detail,
    onTap: onTap,
    trailing: SizedBox(
      width: 88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              formatPercent(progress),
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
          const SizedBox(height: 4),
          ProgressBar(
            value: progress,
            label: 'Avancement',
            color: KatchiColors.blue,
          ),
        ],
      ),
    ),
  );
}

/// Quitte le suivi pour la liste, sans arrêter le partage.
class ShowListButton extends ConsumerWidget {
  const ShowListButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => HeaderButton(
    icon: Icons.view_list_rounded,
    tooltip: 'Voir la liste des partages',
    onPressed: () => ref.read(watchingProvider.notifier).show(list: true),
  );
}
