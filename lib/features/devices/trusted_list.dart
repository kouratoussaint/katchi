import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import 'auto_receive.dart';
import 'trusted_state.dart';

/// Appareils retenus, chacun pouvant être oublié.
class TrustedList extends ConsumerWidget {
  const TrustedList({super.key});

  Future<void> _forget(
    BuildContext context,
    WidgetRef ref,
    TrustedDevice trusted,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Oublier ${trusted.device.name}\u00A0?',
      message: 'Au prochain partage, il faudra de nouveau taper un code.',
      confirmLabel: 'Oublier',
      cancelLabel: 'Garder',
    );
    if (!confirmed) return;
    ref.read(playSoundProvider)(KatchiSound.unpick);
    ref.read(forgetDeviceProvider)(trusted);
  }

  Future<void> _setAuto(
    BuildContext context,
    WidgetRef ref,
    TrustedDevice trusted,
    bool auto,
  ) async {
    if (auto) {
      final confirmed = await confirmAction(
        context,
        title: 'Tout recevoir de ${trusted.device.name}\u00A0?',
        message:
            'Quand KATCHI est ouvert, ses fichiers arriveront sans vous '
            'demander. À garder pour vos propres appareils et vos très '
            'proches.',
        confirmLabel: 'Oui, tout recevoir',
        cancelLabel: 'Non, me demander',
      );
      if (!confirmed) return;
    }
    ref.read(playSoundProvider)(auto ? KatchiSound.pick1 : KatchiSound.unpick);
    await ref.read(setAutoReceiveProvider)(trusted.device, auto);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(trustedDevicesProvider);
    final now = ref.watch(clockProvider)();
    final textTheme = Theme.of(context).textTheme;
    if (devices.isEmpty) {
      return Text(
        'Aucun pour le moment. Après un premier partage, je peux retenir '
        'votre proche.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: context.palette.soft),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final trusted in devices) ...[
          KatchiRow(
            leading: DeviceBadge(
              name: trusted.device.name,
              platform: trusted.device.platform,
              size: 42,
            ),
            title: trusted.device.name,
            subtitle:
                '${trusted.device.platform.label}, '
                '${formatDay(trusted.since, now: now).toLowerCase()}',
            trailing: TextButton(
              onPressed: () => _forget(context, ref, trusted),
              child: Text(
                'Oublier',
                semanticsLabel: 'Oublier ${trusted.device.name}',
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.only(left: 62, bottom: 6),
            title: Text(
              'Appareil de confiance',
              semanticsLabel:
                  'Appareil de confiance\u00A0: ${trusted.device.name}',
              style: textTheme.titleSmall,
            ),
            subtitle: Text(
              trusted.auto
                  ? 'Ses fichiers arrivent sans me demander'
                  : 'Me demander avant chaque envoi',
              style: textTheme.bodySmall?.copyWith(color: context.palette.soft),
            ),
            value: trusted.auto,
            onChanged: (auto) => _setAuto(context, ref, trusted, auto),
          ),
        ],
      ],
    );
  }
}
