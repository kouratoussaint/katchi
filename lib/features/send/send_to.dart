import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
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

/// À qui iront les fichiers, quand la personne l'a choisi dès l'accueil.
class SendTargetBar extends ConsumerWidget {
  const SendTargetBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = ref.watch(sendTargetProvider);
    if (target == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: context.palette.tint,
        borderRadius: KatchiRadius.small,
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              DeviceBadge(
                name: target.name,
                platform: target.platform,
                size: 30,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pour ${target.name}',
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
