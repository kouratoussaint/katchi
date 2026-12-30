import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../design_system/design_system.dart';
import '../devices/auto_receive.dart';
import '../devices/trusted_state.dart';
import '../transfers/transfers_state.dart';
import 'receive_state.dart';

/// Quelqu'un veut envoyer des fichiers : rien n'arrive sans accord.
class RequestSheet extends ConsumerStatefulWidget {
  const RequestSheet({super.key});

  @override
  ConsumerState<RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends ConsumerState<RequestSheet> {
  /// Reste à l'écran pendant que la feuille descend.
  IncomingRequest? _shown;

  static const _previewCount = 3;

  /// Demande pour laquelle « Ne plus me demander » est coché.
  String? _always;

  @override
  Widget build(BuildContext context) {
    final request = _shown =
        ref.watch(incomingRequestsProvider).firstOrNull ?? _shown;
    final actions = ref.watch(receiveActionsProvider);
    if (request == null) return const SizedBox.shrink();
    final IncomingRequest(:sender, :items, :alreadyHere, :group) = request;
    final count = items.length;
    final hidden = count - _previewCount;
    final canTrust = ref
        .watch(trustedDevicesProvider)
        .any((trusted) => trusted.device.id == sender.id && !trusted.auto);
    final always = canTrust && _always == request.id;
    final refuse = switch (actions?.refuse) {
      null => null,
      final refuse => () => refuse(request),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) refuse?.call();
      },
      child: SheetContent(
        pose: TchiPose.offer,
        title: alreadyHere > 0
            ? '${sender.name} vous envoie la suite'
            : group != null
            ? '${sender.name} partage $count\u00A0'
                  '${count < 2 ? 'élément' : 'éléments'} avec $group'
            : '${sender.name} vous envoie $count\u00A0'
                  '${count < 2 ? 'élément' : 'éléments'}',
        message: alreadyHere > 0
            ? 'Il reste ${formatBytes(totalBytes(items) - alreadyHere)} sur '
                  '${formatBytes(totalBytes(items))}'
            : formatBytes(totalBytes(items)),
        children: [
          // Les vignettes attendent l'accord : seuls les noms sont connus.
          RowList(
            children: [
              for (final item in items.take(_previewCount))
                KatchiRow(
                  leading: IconTile(
                    bare: true,
                    child: DrawnIcon(fileIcon(item.kind), size: 31),
                  ),
                  title: item.name,
                  subtitle: fileDetail(item),
                ),
            ],
          ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(left: 54, top: 2),
              child: Text(
                'et $hidden ${hidden == 1 ? 'autre' : 'autres'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (canTrust)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Appareil de confiance\u00A0: ne plus me demander',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              value: always,
              onChanged: (checked) =>
                  setState(() => _always = checked == true ? request.id : null),
            ),
          SizedBox(height: canTrust ? 4 : 16),
          ButtonPair(
            first: SoftButton(label: 'Refuser', onPressed: refuse),
            second: ReceiveButton(
              label: 'Accepter',
              onPressed: switch (actions?.accept) {
                null => null,
                final accept => () {
                  if (always) {
                    unawaited(ref.read(setAutoReceiveProvider)(sender, true));
                  }
                  accept(request);
                },
              },
            ),
          ),
        ],
      ),
    );
  }
}
