import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import 'auto_receive.dart';
import 'trusted_state.dart';

/// Appareils retenus. En toucher un ouvre ses réglages.
class TrustedList extends ConsumerWidget {
  const TrustedList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(trustedDevicesProvider);
    final now = ref.watch(clockProvider)();
    if (devices.isEmpty) {
      return Text(
        'Aucun pour le moment. Après un premier partage, je peux retenir '
        'votre proche.',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: context.palette.soft),
      );
    }
    // Très agrandi, le nom a besoin de toute la largeur.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final trusted in devices)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Surface(
              child: MergeSemantics(
                child: KatchiRow(
                  padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
                  leading: DeviceBadge(
                    name: trusted.device.name,
                    platform: trusted.device.platform,
                    size: 42,
                  ),
                  title: trusted.device.name,
                  subtitle:
                      '${trusted.device.platform.label}, '
                      '${formatDay(trusted.since, now: now).toLowerCase()}',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (trusted.auto && !large)
                        const StatusChip(
                          'De confiance',
                          icon: Icons.verified_user_outlined,
                        ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.palette.soft,
                      ),
                    ],
                  ),
                  onTap: () {
                    ref.read(playSoundProvider)(KatchiSound.tap);
                    showKatchiSheet<void>(
                      context,
                      builder: (_) => _TrustedSheet(trusted.device.id),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Un appareil retenu : lui faire confiance, ou l'oublier.
class _TrustedSheet extends ConsumerWidget {
  const _TrustedSheet(this.id);

  final String id;

  Future<void> _forget(
    BuildContext context,
    WidgetRef ref,
    TrustedDevice trusted,
  ) async {
    final forget = ref.read(forgetDeviceProvider);
    final play = ref.read(playSoundProvider);
    final confirmed = await confirmAction(
      context,
      title: 'Oublier ${trusted.device.name}\u00A0?',
      message: 'Au prochain partage, il faudra de nouveau taper un code.',
      confirmLabel: 'Oublier',
      cancelLabel: 'Garder',
    );
    if (!confirmed) return;
    if (context.mounted) Navigator.pop(context);
    play(KatchiSound.unpick);
    forget(trusted);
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
      if (!confirmed || !context.mounted) return;
    }
    ref.read(playSoundProvider)(auto ? KatchiSound.pick1 : KatchiSound.unpick);
    await ref.read(setAutoReceiveProvider)(trusted.device, auto);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trusted = ref
        .watch(trustedDevicesProvider)
        .where((trusted) => trusted.device.id == id)
        .firstOrNull;
    if (trusted == null) return const SizedBox.shrink();
    final textTheme = Theme.of(context).textTheme;
    final now = ref.watch(clockProvider)();
    return SheetContent(
      pose: trusted.auto ? TchiPose.yes : TchiPose.idle,
      title: trusted.device.name,
      message:
          '${trusted.device.platform.label}, retenu '
          '${formatDay(trusted.since, now: now).toLowerCase()}',
      children: [
        Surface(
          lifted: false,
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 2,
            ),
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
        ),
        const SizedBox(height: 14),
        ButtonPair(
          first: SoftButton(
            label: 'Oublier',
            onPressed: () => _forget(context, ref, trusted),
          ),
          second: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fermer'),
          ),
        ),
      ],
    );
  }
}
