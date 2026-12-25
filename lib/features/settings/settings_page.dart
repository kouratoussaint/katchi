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
import '../../network/discovery/bluetooth_discovery.dart';
import 'bluetooth_state.dart';
import 'rename_dialog.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(deviceNameProvider);
    final trusted = ref.watch(trustedDevicesProvider).length;
    final bluetooth = ref.watch(bluetoothStateProvider);
    final textTheme = Theme.of(context).textTheme;
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(title, style: textTheme.titleMedium),
      ),
    );

    final (device, search, security, privacy, about) = (
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Recherche'),
          KatchiCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 4,
              ),
              secondary: const Icon(
                Icons.bluetooth_rounded,
                color: KatchiColors.blue,
              ),
              title: Text(
                'Trouver aussi par Bluetooth',
                style: textTheme.titleSmall,
              ),
              subtitle: Text(
                switch (bluetooth.problem) {
                  BluetoothStatus.denied =>
                    'Bluetooth non autorisé. Autorisez-le pour KATCHI dans les '
                        'réglages du système, puis réessayez.',
                  BluetoothStatus.off =>
                    'Le Bluetooth est éteint. Allumez-le pour que cette option '
                        'serve.',
                  BluetoothStatus.unsupported =>
                    'Cet appareil ne le permet pas.',
                  _ =>
                    'Utile si le Wi-Fi bloque la recherche. À activer sur les '
                        'deux appareils. Les fichiers passent toujours par le '
                        'Wi-Fi.',
                },
                style: textTheme.bodySmall?.copyWith(
                  color: bluetooth.problem == null
                      ? KatchiColors.nightMuted
                      : KatchiColors.danger,
                ),
              ),
              value: bluetooth.enabled,
              onChanged: ref.watch(setBluetoothProvider),
            ),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          section('Confidentialité'),
          KatchiCard(
            child: Text(
              '${AppInfo.name} est conçu pour les transferts locaux : sans '
              'compte, sans publicité et sans envoi de vos fichiers vers un '
              'serveur distant.',
              style: textTheme.bodyMedium,
            ),
          ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
      ),
    );
    const gap = SizedBox(height: 24);
    return KatchiPage(
      title: AppDestination.settings.label,
      children: [
        if (context.isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(children: [device, gap, search, gap, security]),
              ),
              const SizedBox(width: 24),
              Expanded(child: Column(children: [privacy, gap, about])),
            ],
          )
        else ...[
          device,
          gap,
          search,
          gap,
          security,
          gap,
          privacy,
          gap,
          about,
        ],
      ],
    );
  }
}
