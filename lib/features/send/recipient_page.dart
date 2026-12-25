import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/format.dart';
import '../../core/models/file_item.dart';
import '../../design_system/design_system.dart';
import '../devices/nearby_devices_section.dart';
import '../transfers/transfers_state.dart';
import 'send_state.dart';

/// Choix de l'appareil destinataire, après la sélection des fichiers.
class RecipientPage extends ConsumerWidget {
  const RecipientPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checked = ref.watch(sendSelectionProvider).checked;
    final actions = ref.watch(sendActionsProvider);
    final busy = ref.watch(transferBusyProvider);
    return KatchiPage(
      title: 'Choisir un appareil',
      onBack: () => context.go(AppDestination.send.path),
      backOnWide: true,
      children: [
        if (checked.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
              'À envoyer : ${checked.length} '
              '${checked.length < 2 ? 'élément' : 'éléments'}, '
              '${formatBytes(totalBytes(checked))}. '
              '${busy ? 'Un transfert est déjà en cours.' : 'Le destinataire devra accepter.'}',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        NearbyDevicesSection(
          onSelect: checked.isEmpty || busy ? null : actions?.sendTo,
        ),
      ],
    );
  }
}
