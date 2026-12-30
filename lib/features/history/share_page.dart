import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../send/send_page.dart';
import '../send/send_state.dart';
import '../transfers/open_received.dart';
import '../transfers/received_thumbs.dart';
import '../transfers/transfers_state.dart';
import 'history_state.dart';

/// Détail d'un partage : avec qui, quand, et chaque fichier avec sa taille et
/// son heure d'arrivée.
class SharePage extends ConsumerWidget {
  const SharePage({super.key, required this.id, required this.from});

  /// Nul pour le partage qui vient de finir.
  final int? id;

  /// Écran où revenir.
  final String from;

  /// Android ne redonne pas encore un dossier entier à KATCHI.
  static bool _canForward(SharedItem item) =>
      !item.place!.startsWith('dossier:');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = this.id;
    final share = id == null
        ? switch (ref.watch(lastResultProvider)) {
            null => null,
            final last => (last, last.items.length),
          }
        : ref.watch(shareProvider(id));
    final now = ref.watch(clockProvider)();
    void back() => context.go(from);
    if (share == null) {
      return KatchiPage(
        title: 'Détail du partage',
        onBack: back,
        children: const [
          Moment(
            pose: TchiPose.think,
            title: 'Je ne le trouve plus',
            message: 'Ce partage a été effacé de la liste.',
          ),
        ],
      );
    }
    final (record, total) = share;
    final TransferRecord(:direction, :outcome, :items, :startedAt) = record;
    final sent = direction == TransferDirection.send;
    final completed = outcome == TransferOutcome.completed;
    final side = context.pageMargin;
    final finished = formatTime(record.finishedAt);
    final started = startedAt == null ? null : formatTime(startedAt);
    final duration = record.duration;
    final speed = completed && duration != null && duration.inSeconds > 0
        ? record.bytes / (duration.inMilliseconds / 1000)
        : null;
    final facts = [
      (sent ? 'Envoyé à' : 'Reçu de', record.peerName),
      (
        'Quand',
        '${formatDay(record.finishedAt, now: now)}, '
            '${started == null || started == finished ? 'à $finished' : 'de $started à $finished'}',
      ),
      (
        'En tout',
        '${formatFileCount(record.fileCount)}, ${formatBytes(record.bytes)}',
      ),
      if (completed && duration != null && duration.inSeconds > 0)
        (
          'Durée',
          speed == null
              ? formatDuration(duration)
              : '${formatDuration(duration)}, à ${formatSpeed(speed)}',
        ),
      (
        'Résultat',
        switch (outcome) {
          TransferOutcome.completed => sent ? 'Tout est arrivé' : 'Tout est là',
          TransferOutcome.cancelled => 'Arrêté avant la fin',
          TransferOutcome.refused => 'Pas accepté',
          TransferOutcome.failed => 'Pas abouti',
        },
      ),
      if (record.isPartial) (sent ? 'Arrivés' : 'Gardés', keptCount(record)),
      if (record.savedIn case final place?) ('Rangé dans', place),
    ];
    final openFolder = !sent && record.keptFiles > 0
        ? ref.watch(transferActionsProvider)?.openReceivedFiles
        : null;
    final groups = byType([
      for (final (i, item) in items.indexed) item.file('$i'),
    ]);

    final openable = items.any((item) => !sent && item.place != null);
    final hint = Text(
      'Touchez un fichier pour l’ouvrir.',
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: context.palette.soft),
    );

    return KatchiPage.fill(
      title: 'Détail du partage',
      onBack: back,
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 4, side, 0),
            sliver: SliverToBoxAdapter(
              child: KatchiCard(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: context.isWide ? 12 : 16,
                ),
                child: context.isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _Facts(facts.sublist(0, facts.length ~/ 2)),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: _Facts(facts.sublist(facts.length ~/ 2)),
                          ),
                        ],
                      )
                    : _Facts(facts),
              ),
            ),
          ),
          if (items.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 18, side, 0),
              sliver: const SliverToBoxAdapter(
                child: TchiGuide(
                  pose: TchiPose.think,
                  text:
                      'À ce moment-là, je ne notais pas encore la liste des '
                      'fichiers.',
                  size: 92,
                ),
              ),
            ),
          if (openable && !context.isWide)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 12, side, 0),
              sliver: SliverToBoxAdapter(child: hint),
            ),
          for (final MapEntry(key: type, value: files) in groups.entries) ...[
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                context.isWide ? 8 : 14,
                side,
                4,
              ),
              sliver: SliverToBoxAdapter(
                child: TypeTitle(
                  type: type,
                  items: files,
                  action:
                      openable && context.isWide && type == groups.keys.first
                      ? hint
                      : null,
                ),
              ),
            ),
            SliverSurface(
              side: side,
              sliver: SliverList.separated(
                itemCount: files.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: context.palette.line),
                itemBuilder: (_, i) {
                  final file = files[i];
                  final item = items[int.parse(file.id)];
                  final at = item.doneAt;
                  final part = item.keptFiles;
                  final word = sent ? 'envoyé' : 'reçu';
                  // Un dossier arrivé en partie s'ouvre aussi.
                  final here = !sent && item.place != null;
                  return KatchiRow(
                    onTap: here ? () => openReceived(context, ref, item) : null,
                    leading: IconTile(
                      bare: true,
                      child: here && at != null
                          ? SizedBox.expand(
                              child: ReceivedPreviewImage(item, iconSize: 31),
                            )
                          : DrawnIcon(fileIcon(file.kind), size: 31),
                    ),
                    title: file.name,
                    subtitle: part != null
                        ? '$part sur ${item.childCount} '
                              '${part < 2 ? word : '${word}s'}'
                        : at == null
                        ? '${fileDetail(file)}, pas $word'
                        : '${fileDetail(file)}, à ${formatTime(at)}',
                    trailing: here && at != null && _canForward(item)
                        ? IconButton(
                            tooltip: 'Envoyer ${file.name} à quelqu’un',
                            onPressed: () =>
                                forwardReceived(context, ref, item),
                            icon: Icon(
                              KatchiIcons.avion,
                              size: 20,
                              color: context.palette.accent,
                            ),
                          )
                        : at == null
                        ? null
                        : Icon(
                            Icons.check_circle_rounded,
                            size: 20,
                            color: context.palette.accent,
                            semanticLabel: 'Arrivé',
                          ),
                  );
                },
              ),
            ),
          ],
          if (total > items.length)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 12, side, 0),
              sliver: SliverToBoxAdapter(
                child: Text(
                  'et ${total - items.length} autres éléments',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          if (openFolder != null)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 18, side, 0),
              sliver: SliverToBoxAdapter(
                child: SoftButton(
                  icon: Icons.folder_open_rounded,
                  label: 'Ouvrir le dossier',
                  onPressed: openFolder,
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 12)),
        ],
      ),
    );
  }
}

class _Facts extends StatelessWidget {
  const _Facts(this.facts);

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, (label, value)) in facts.indexed)
        Padding(
          padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
          child: _Fact(label: label, value: value),
        ),
    ],
  );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final name = Text(
      label,
      style: textTheme.bodyMedium?.copyWith(color: context.palette.soft),
    );
    final text = Text(value, style: textTheme.titleSmall);
    return MergeSemantics(
      child: MediaQuery.textScalerOf(context).scale(1) >= 1.3
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [name, text],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 96, child: name),
                Expanded(child: text),
              ],
            ),
    );
  }
}
