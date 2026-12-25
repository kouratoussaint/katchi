import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/feature_availability.dart';
import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'devices_state.dart';

class TrustedDevicesPage extends ConsumerWidget {
  const TrustedDevicesPage({super.key});

  Future<void> _forget(
    BuildContext context,
    ValueChanged<TrustedDevice> forget,
    TrustedDevice trusted,
  ) async {
    final confirmed = await confirmAction(
      context,
      title: 'Retirer cet appareil ?',
      message:
          '«\u00A0${trusted.device.name}\u00A0» devra de nouveau être approuvé avant un '
          'transfert.',
      confirmLabel: 'Retirer',
      cancelLabel: 'Conserver',
    );
    if (confirmed) forget(trusted);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(trustedDevicesProvider);
    final forget = ref.watch(deviceActionsProvider)?.forget;
    final now = ref.watch(clockProvider)();
    return KatchiPage(
      title: 'Appareils de confiance',
      onBack: () => context.go(AppDestination.settings.path),
      backOnWide: true,
      children: [
        const FeatureNotice(
          feature: KatchiFeature.trustedDevices,
          message:
              'L’ajout d’appareils de confiance n’est pas encore disponible '
              'dans cette version.',
        ),
        if (devices.isEmpty)
          const KatchiCard(
            child: EmptyState(
              icon: Icons.verified_user_outlined,
              title: 'Aucun appareil de confiance',
              message: 'Les appareils que vous aurez approuvés seront ici.',
            ),
          )
        else
          KatchiCard(
            padding: EdgeInsets.zero,
            child: RowList(
              children: [
                for (final trusted in devices)
                  KatchiRow(
                    icon: deviceIcon(trusted.device.platform),
                    color: KatchiColors.blue,
                    title: trusted.device.name,
                    subtitle:
                        '${trusted.device.platform.label} • Approuvé : '
                        '${formatDay(trusted.since, now: now)}',
                    trailing: IconButton(
                      tooltip: 'Retirer ${trusted.device.name}',
                      color: KatchiColors.danger,
                      onPressed: forget == null
                          ? null
                          : () => _forget(context, forget, trusted),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
