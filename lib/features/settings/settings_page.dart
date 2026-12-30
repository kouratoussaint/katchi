import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/app_info.dart';
import '../../core/preferences.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../network/discovery/bluetooth_discovery.dart';
import '../devices/local_device.dart';
import '../devices/trusted_list.dart';
import '../devices/trusted_state.dart';
import '../receive/receive_state.dart';
import 'bluetooth_state.dart';
import 'rename_dialog.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final name = ref.watch(deviceNameProvider);
    final bluetooth = ref.watch(bluetoothStateProvider);
    final preferences = ref.watch(preferencesProvider);
    final change = ref.read(preferencesProvider.notifier);
    final platform = ref.watch(devicePlatformProvider);

    Widget card(Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: KatchiCard(padding: EdgeInsets.zero, child: child),
    );
    Widget toggle({
      required IconData icon,
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
      bool problem = false,
    }) => card(
      SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        secondary: Icon(icon, color: palette.accent),
        title: Text(title, style: textTheme.titleSmall),
        subtitle: Text(
          subtitle,
          style: textTheme.bodySmall?.copyWith(
            color: problem ? palette.danger : palette.soft,
          ),
        ),
        value: value,
        onChanged: onChanged,
      ),
    );
    Widget link({
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
      Color? iconColor,
    }) => card(
      KatchiLinkTile(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
        onTap: onTap,
      ),
    );

    final mine = [
      link(
        icon: platform.isMobile
            ? KatchiIcons.telephone
            : KatchiIcons.ordinateur,
        title: 'Mon nom pour les autres',
        subtitle: name ?? '…',
        onTap: () async {
          final entered = await askForName(context, name ?? '');
          if (entered == null) return;
          await ref.read(localDeviceProvider.notifier).rename(entered);
          final receive = ref.read(receiveControllerProvider.notifier);
          if (receive.isRunning) await receive.start();
        },
      ),
      toggle(
        icon: KatchiIcons.son,
        title: 'Sons',
        subtitle: 'À chaque étape du partage',
        value: preferences.sounds,
        onChanged: (on) {
          change.setSounds(on);
          ref.read(playSoundProvider)(KatchiSound.tap);
        },
      ),
      card(
        _DarkChoice(
          value: preferences.dark,
          onChanged: (mode) {
            ref.read(playSoundProvider)(KatchiSound.tap);
            change.setDark(mode);
          },
        ),
      ),
      if (ref.watch(standByProvider) != null)
        toggle(
          icon: Icons.notifications_active_outlined,
          title: 'Recevoir même hors de l’écran',
          subtitle:
              'Quand vous étiez prêt à recevoir, KATCHI reste joignable '
              'derrière une autre application',
          value: preferences.background,
          onChanged: (on) {
            ref.read(playSoundProvider)(KatchiSound.tap);
            change.setBackground(on);
          },
        ),
      if (ref.watch(menuBarProvider) != null)
        toggle(
          icon: Icons.web_asset_rounded,
          title: 'Rester en haut de l’écran',
          subtitle: 'Des raccourcis dans la barre du Mac, même fenêtre fermée',
          value: preferences.menuBar,
          onChanged: (on) {
            ref.read(playSoundProvider)(KatchiSound.tap);
            change.setMenuBar(on);
          },
        ),
      toggle(
        icon: KatchiIcons.bluetooth,
        title: 'Chercher aussi par Bluetooth',
        subtitle: switch (bluetooth.problem) {
          BluetoothStatus.denied =>
            'Donnez votre accord dans les réglages de l’appareil, puis '
                'réessayez.',
          BluetoothStatus.off =>
            'Le Bluetooth est éteint. Allumez-le pour que ça serve.',
          BluetoothStatus.unsupported => 'Cet appareil ne le permet pas.',
          _ =>
            'Si vos proches n’apparaissent pas. À allumer sur les deux '
                'appareils.',
        },
        problem: bluetooth.problem != null,
        value: bluetooth.enabled,
        onChanged: ref.watch(setBluetoothProvider),
      ),
    ];
    final more = [
      if (!context.isWide)
        link(
          icon: AppDestination.devices.icon,
          title: 'Appareils autour de vous',
          subtitle: 'Relier un appareil avant de partager',
          onTap: () => context.go(AppDestination.devices.path),
        ),
      link(
        icon: KatchiIcons.bouclier,
        iconColor: context.palette.ink,
        title: 'Appareils retenus',
        subtitle: switch (ref.watch(trustedDevicesProvider).length) {
          0 => 'Aucun pour le moment',
          1 => '1 appareil',
          final count => '$count appareils',
        },
        onTap: () => context.go(AppRoutes.trusted),
      ),
      link(
        icon: KatchiIcons.cadenas,
        iconColor: context.palette.ink,
        title: 'Confidentialité',
        subtitle: 'Où vont vos fichiers, et ce que KATCHI garde',
        onTap: () => context.go(AppRoutes.privacy),
      ),
      link(
        icon: KatchiIcons.info,
        title: 'À propos de KATCHI',
        subtitle: '${AppInfo.name} by ${AppInfo.publisher}, ${AppInfo.version}',
        onTap: () => context.go(AppRoutes.about),
      ),
    ];
    return KatchiPage(
      title: AppDestination.settings.label,
      guide: const TchiGuide(
        pose: TchiPose.show,
        text: 'Arrangez-moi comme vous aimez.',
        size: 72,
      ),
      children: context.isWide
          ? [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: mine)),
                  const SizedBox(width: 24),
                  Expanded(child: Column(children: more)),
                ],
              ),
            ]
          : [...mine, ...more],
    );
  }
}

/// Appareils retenus, depuis les réglages.
class TrustedPage extends StatelessWidget {
  const TrustedPage({super.key});

  @override
  Widget build(BuildContext context) => KatchiPage(
    title: 'Appareils retenus',
    onBack: () => context.go(AppDestination.settings.path),
    guide: const TchiGuide(
      pose: TchiPose.idle,
      text: 'Je les reconnais tout seul. Touchez-en un pour changer cela.',
      size: 84,
    ),
    children: const [
      Align(
        alignment: Alignment.centerLeft,
        child: MaxWidth(560, child: TrustedList()),
      ),
    ],
  );
}

/// Ce que devient ce qui est partagé, en mots simples.
class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key});

  static const _facts = [
    (
      Icons.wifi_rounded,
      'Jamais sur Internet',
      'Vos fichiers vont directement d’un appareil à l’autre, sur le même '
          'Wi-Fi. Personne d’autre ne les voit passer\u00A0: l’envoi est '
          'chiffré.',
    ),
    (
      Icons.how_to_reg_outlined,
      'Toujours avec votre accord',
      'Rien n’arrive sans votre oui, sauf d’un appareil que vous avez choisi '
          'de confiance.',
    ),
    (
      Icons.history_rounded,
      'La liste des partages reste ici',
      'KATCHI note le nom, la taille et l’heure de chaque fichier, sur cet '
          'appareil seulement. Vous pouvez l’effacer dans Transferts.',
    ),
    (
      Icons.person_off_outlined,
      'Sans compte et sans publicité',
      'KATCHI ne vous demande ni adresse ni numéro, et ne vous suit pas.',
    ),
    (
      Icons.badge_outlined,
      'Votre nom se voit',
      'Quand vous recevez, les appareils du même Wi-Fi voient le nom de '
          'celui-ci. Vous le changez dans Réglages.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    return KatchiPage(
      title: 'Confidentialité',
      onBack: () => context.go(AppDestination.settings.path),
      guide: const TchiGuide(
        pose: TchiPose.yes,
        text: 'Je porte vos fichiers, je ne les ouvre pas.',
        size: 84,
      ),
      children: [
        for (final (icon, title, text) in _facts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: KatchiCard(
              child: MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: palette.accent),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            text,
                            style: textTheme.bodyMedium?.copyWith(
                              color: palette.soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AboutKatchiPage extends StatelessWidget {
  const AboutKatchiPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final soft = textTheme.bodyMedium?.copyWith(color: context.palette.soft);
    return KatchiPage(
      title: 'À propos de KATCHI',
      onBack: () => context.go(AppDestination.settings.path),
      children: [
        const SizedBox(height: 8),
        const Center(child: Tchi(pose: TchiPose.wave, size: 150)),
        const SizedBox(height: 14),
        const Center(child: KatchiHorizontalLogo(height: 46)),
        const SizedBox(height: 10),
        Text(
          AppInfo.tagline,
          textAlign: TextAlign.center,
          style: textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          '${AppInfo.name} by ${AppInfo.publisher}\nVersion ${AppInfo.version}',
          textAlign: TextAlign.center,
          style: soft,
        ),
        const SizedBox(height: 24),
        Center(
          child: MaxWidth(
            460,
            child: KatchiCard(
              padding: EdgeInsets.zero,
              child: KatchiLinkTile(
                icon: Icons.article_outlined,
                title: 'Licences',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppInfo.name,
                  applicationVersion: AppInfo.version,
                  useRootNavigator: true,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Écran sombre : suivre le téléphone ou l'ordinateur, ou décider ici.
class _DarkChoice extends StatelessWidget {
  const _DarkChoice({required this.value, required this.onChanged});

  final DarkMode value;
  final ValueChanged<DarkMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(KatchiIcons.palette, color: palette.ink),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Écran sombre', style: textTheme.titleSmall),
                    Text(
                      value == DarkMode.system
                          ? 'Comme le reste de cet appareil'
                          : 'Plus doux le soir',
                      style: textTheme.bodySmall?.copyWith(color: palette.soft),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<DarkMode>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              minimumSize: const Size(48, 48),
              foregroundColor: palette.ink,
              selectedForegroundColor: KatchiColors.white,
              selectedBackgroundColor: KatchiColors.blue,
              side: BorderSide(color: palette.line),
              textStyle: textTheme.labelLarge,
              shape: const RoundedRectangleBorder(
                borderRadius: KatchiRadius.small,
              ),
            ),
            segments: const [
              ButtonSegment(value: DarkMode.system, label: Text('Auto')),
              ButtonSegment(value: DarkMode.on, label: Text('Oui')),
              ButtonSegment(value: DarkMode.off, label: Text('Non')),
            ],
            selected: {value},
            onSelectionChanged: (choice) => onChanged(choice.single),
          ),
        ],
      ),
    );
  }
}
