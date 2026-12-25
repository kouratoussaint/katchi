import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/app_info.dart';
import '../../design_system/design_system.dart';
import '../devices/local_device.dart';
import '../devices/trusted_state.dart';
import '../receive/receive_state.dart';
import 'rename_dialog.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(deviceNameProvider);
    final trusted = ref.watch(trustedDevicesProvider).length;
    final textTheme = Theme.of(context).textTheme;
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(title, style: textTheme.titleMedium),
      ),
    );

    return KatchiPage(
      title: AppDestination.settings.label,
      children: [
        section('Cet appareil'),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: KatchiLinkTile(
            icon: Icons.badge_outlined,
            title: 'Nom affiché aux autres appareils',
            subtitle: name ?? 'Chargement…',
            onTap: () async {
              final entered = await askForName(context, name ?? '');
              if (entered == null) return;
              await ref.read(localDeviceProvider.notifier).rename(entered);
              final receive = ref.read(receiveControllerProvider.notifier);
              if (receive.isRunning) await receive.start();
            },
          ),
        ),
        const SizedBox(height: 24),
        section('Sécurité'),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: KatchiLinkTile(
            icon: Icons.verified_user_outlined,
            title: 'Appareils de confiance',
            subtitle: switch (trusted) {
              0 => 'Aucun appareil enregistré',
              1 => '1 appareil enregistré',
              _ => '$trusted appareils enregistrés',
            },
            onTap: () => context.go(AppRoutes.trustedDevices),
          ),
        ),
        const SizedBox(height: 24),
        section('Confidentialité'),
        KatchiCard(
          child: Text(
            '${AppInfo.name} est conçu pour les transferts locaux : sans '
            'compte, sans publicité et sans envoi de vos fichiers vers un '
            'serveur distant.',
            style: textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 24),
        section('À propos'),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: KatchiColors.blue,
                ),
                title: Text(
                  '${AppInfo.name} by ${AppInfo.publisher}',
                  style: textTheme.titleSmall,
                ),
                subtitle: Text(
                  'Version ${AppInfo.version}',
                  style: textTheme.bodySmall,
                ),
              ),
              const Divider(height: 1, color: KatchiColors.border),
              KatchiLinkTile(
                icon: Icons.article_outlined,
                title: 'Licences des composants',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppInfo.name,
                  applicationVersion: AppInfo.version,
                  useRootNavigator: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
