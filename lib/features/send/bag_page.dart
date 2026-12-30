import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../transfers/transfers_state.dart';
import 'file_thumb.dart';
import 'send_page.dart';
import 'send_state.dart';
import 'send_to.dart';

/// Tout ce qui va partir, rangé par type, avant de choisir à qui l'envoyer.
class BagPage extends ConsumerWidget {
  const BagPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checked = ref.watch(sendSelectionProvider).checked;
    final actions = ref.watch(sendActionsProvider);
    final target = ref.watch(sendTargetProvider);
    final group = ref.watch(sendGroupTargetProvider);
    final busy = ref.watch(transferBusyProvider);
    final direct = group != null || (target != null && !busy);
    final side = context.pageMargin;
    void leave() => context.go(AppDestination.send.path);
    void remove(Iterable<FileItem> items) {
      ref.read(playSoundProvider)(KatchiSound.unpick);
      final all = actions?.uncheck;
      if (all != null) {
        all(items);
      } else {
        items.forEach(actions!.toggle);
      }
    }

    final count = checked.length;
    return KatchiPage.fill(
      title: 'Votre sacoche',
      onBack: leave,
      body: Column(
        children: [
          if (count > 0)
            Padding(
              padding: EdgeInsets.fromLTRB(side, 0, side, 8),
              child: const Align(
                alignment: Alignment.centerLeft,
                child: MaxWidth(460, child: SendTargetBar()),
              ),
            ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  sliver: SliverToBoxAdapter(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: MaxWidth(
                        460,
                        child: count == 0
                            ? const TchiGuide(
                                pose: TchiPose.think,
                                text: 'Ma sacoche est vide.',
                                size: 84,
                              )
                            : TchiGuide(
                                pose: TchiPose.show,
                                text:
                                    'J’ai tout rangé par type. Retirez ce qui '
                                    'est de trop, puis en route\u00A0!',
                                size: 84,
                              ),
                      ),
                    ),
                  ),
                ),
                for (final MapEntry(key: type, value: items) in byType(
                  checked,
                ).entries) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(side, 10, side, 0),
                    sliver: SliverToBoxAdapter(
                      child: TypeTitle(
                        type: type,
                        items: items,
                        action: items.length < 2
                            ? null
                            : TextButton(
                                onPressed: actions == null
                                    ? null
                                    : () => remove(items),
                                child: Text(
                                  'Tout retirer',
                                  semanticsLabel:
                                      'Tout retirer de ${type.label}',
                                ),
                              ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: side),
                    sliver: SliverList.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: context.palette.line),
                      itemBuilder: (_, i) => KatchiRow(
                        leading: IconTile(
                          child: SizedBox.expand(
                            child: FileThumb(item: items[i]),
                          ),
                        ),
                        title: items[i].name,
                        subtitle: fileDetail(items[i]),
                        trailing: IconButton(
                          tooltip: 'Retirer ${items[i].name}',
                          onPressed: actions == null
                              ? null
                              : () => remove([items[i]]),
                          icon: const Icon(Icons.close_rounded, size: 21),
                        ),
                      ),
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
              ],
            ),
          ),
          PageFooter(
            child: ButtonPair(
              first: SoftButton(
                icon: Icons.add_rounded,
                label: 'Ajouter',
                onPressed: leave,
              ),
              second: FilledButton(
                onPressed: actions == null || count == 0
                    ? null
                    : group != null
                    ? () => sendToGroup(context, ref, group)
                    : target != null && !busy
                    ? () => sendToDevice(context, ref, target, checked)
                    : () {
                        ref.read(playSoundProvider)(KatchiSound.tap);
                        context.go(AppRoutes.recipient);
                      },
                child: Text(
                  count == 0
                      ? 'Continuer'
                      : direct
                      ? 'Envoyer, ${formatBytes(totalBytes(checked))}'
                      : 'Continuer, ${formatBytes(totalBytes(checked))}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
