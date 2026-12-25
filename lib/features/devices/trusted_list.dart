import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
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
      message:
          'Au prochain partage, vous comparerez de nouveau un code avec lui.',
      confirmLabel: 'Oublier',
      cancelLabel: 'Garder',
    );
    if (!confirmed) return;
    ref.read(playSoundProvider)(KatchiSound.unpick);
    ref.read(forgetDeviceProvider)(trusted);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(trustedDevicesProvider);
    final now = ref.watch(clockProvider)();
    if (devices.isEmpty) {
      return Text(
        'Personne pour le moment. Après un premier partage, je peux retenir '
        'votre proche.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: context.palette.soft),
      );
    }
    return RowList(
      children: [
        for (final trusted in devices)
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
      ],
    );
  }
}
