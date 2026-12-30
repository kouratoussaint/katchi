import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/models/share_group.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
import '../groups/group_share_state.dart';
import '../groups/group_strip.dart';
import 'send_state.dart';

/// Envoie la sélection à [device]. Une application d'Android ne sert à rien
/// ailleurs : autant le dire avant.
Future<void> sendToDevice(
  BuildContext context,
  WidgetRef ref,
  Device device,
  List<FileItem> items,
) async {
  ref.read(playSoundProvider)(KatchiSound.tap);
  final apps = items.any(
    (item) => item is InstalledApp || item.name.endsWith('.apk'),
  );
  if (apps && device.platform != DevicePlatform.android) {
    final confirmed = await confirmAction(
      context,
      title: 'Envoyer quand même\u00A0?',
      message:
          'Ces applications s’installent seulement sur un téléphone Android. '
          '${device.name} pourra juste les garder.',
      confirmLabel: 'Envoyer',
      cancelLabel: 'Choisir un autre',
    );
    if (!confirmed || !context.mounted) return;
  }
  ref.read(sendActionsProvider)?.sendTo(device);
}

/// Envoie la sélection à tout un groupe.
Future<void> sendToGroup(
  BuildContext context,
  WidgetRef ref,
  ShareGroup group,
) async {
  final send = ref.read(sendActionsProvider)?.sendToGroup;
  if (send == null) return;
  if (group.members.length < 2) {
    showNotice(context, '${group.name} ne compte encore personne d’autre.');
    return;
  }
  ref.read(playSoundProvider)(KatchiSound.tap);
  if (await send(group) || !context.mounted) return;
  final open = ref.read(groupShareProvider);
  showNotice(
    context,
    'Un partage avec ${open?.group.name ?? 'un groupe'} est encore ouvert. '
    'Arrêtez-le d’abord dans Transferts.',
  );
}

/// À qui iront les fichiers, quand la personne l'a choisi avant eux.
class SendTargetBar extends ConsumerWidget {
  const SendTargetBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final device = ref.watch(sendTargetProvider);
    final group = ref.watch(sendGroupTargetProvider);
    final name = device?.name ?? group?.name;
    if (name == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: context.palette.tint,
        borderRadius: KatchiRadius.small,
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              if (device != null)
                DeviceBadge(name: name, platform: device.platform, size: 30)
              else
                const GroupBadge(size: 32),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pour $name',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Choisir quelqu’un d’autre',
                onPressed: ref
                    .read(sendTargetControllerProvider.notifier)
                    .clear,
                icon: const Icon(Icons.close_rounded, size: 21),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
