import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../../network/local_wifi.dart';
import 'hotspot_state.dart';

/// Relier deux appareils quand il n'y a pas de Wi-Fi commun.
class WithoutWifiPage extends ConsumerWidget {
  const WithoutWifiPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(hotspotStateProvider);
    final actions = ref.watch(hotspotActionsProvider);
    final platform = ref.watch(devicePlatformProvider);
    final hotspot = actions == null
        ? null
        : KatchiCard(
            child: switch (state) {
              HotspotOff() => EmptyState(
                icon: Icons.wifi_tethering_rounded,
                title: 'Créer un point d’accès',
                message:
                    'Ce téléphone crée un réseau rien que pour KATCHI. Il est '
                    'sans Internet : vos données mobiles ne sont pas utilisées.',
                action: FilledButton.icon(
                  onPressed: actions.start,
                  icon: const Icon(Icons.wifi_tethering_rounded, size: 20),
                  label: const Text('Créer le point d’accès'),
                ),
              ),
              HotspotStarting() => const EmptyState(
                illustration: SizedBox.square(
                  dimension: 44,
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Création en cours',
                  ),
                ),
                title: 'Création du réseau…',
                message: 'Android peut demander une autorisation.',
              ),
              HotspotFailed(:final failure) => EmptyState(
                icon: Icons.wifi_tethering_error_rounded,
                tone: StateTone.danger,
                title: 'Point d’accès non créé',
                message: failure.message,
                action: FilledButton.icon(
                  onPressed: actions.start,
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  label: const Text('Réessayer'),
                ),
              ),
              HotspotOn(:final access) => _Active(
                access: access,
                onStop: actions.stop,
              ),
            },
          );
    final steps = KatchiCard(
      child: _Steps(
        title: state is HotspotOn
            ? 'Sur l’autre appareil'
            : hotspot == null
            ? 'Comment faire'
            : 'Ou par les réglages du téléphone',
        steps: state is HotspotOn ? _joinSteps : _hostSteps(platform),
        note: state is! HotspotOn && platform.isMobile ? _dataWarning : null,
      ),
    );
    return KatchiPage(
      title: 'Sans Wi-Fi commun',
      onBack: () => context.go(AppDestination.receive.path),
      backOnWide: true,
      children: [
        if (hotspot != null && context.isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: hotspot),
              const SizedBox(width: 24),
              Expanded(child: steps),
            ],
          )
        else ...[
          if (hotspot != null) ...[hotspot, const SizedBox(height: 16)],
          steps,
        ],
      ],
    );
  }

  static const _joinSteps = [
    'Téléphone Android : dans KATCHI, ouvrez Appareils, puis Scanner un QR '
        'Code. Le QR Code de l’écran Recevoir contient déjà ce réseau.',
    'iPhone ou ordinateur : choisissez ce réseau dans les réglages Wi-Fi, avec '
        'le mot de passe ci-dessus.',
    'Revenez dans KATCHI et cherchez cet appareil, ou scannez son QR Code.',
  ];

  static List<String> _hostSteps(DevicePlatform platform) => switch (platform) {
    DevicePlatform.android => const [
      'Ouvrez les réglages du téléphone et activez le point d’accès mobile, '
          'ou partage de connexion.',
      'Connectez l’autre appareil à ce réseau Wi-Fi.',
      'Revenez dans KATCHI et activez la réception sur l’un des deux.',
    ],
    DevicePlatform.ios => const [
      'Ouvrez Réglages, Partage de connexion, puis « Autoriser d’autres '
          'utilisateurs ».',
      'Connectez l’autre appareil à ce réseau Wi-Fi.',
      'Revenez dans KATCHI et activez la réception sur l’un des deux.',
    ],
    DevicePlatform.windows => const [
      'Le plus simple : créez le point d’accès sur un téléphone Android, dans '
          'KATCHI, puis connectez ce PC à ce réseau.',
      'Sinon, ouvrez Paramètres, Réseau et Internet, Point d’accès sans fil '
          'mobile, et activez-le.',
      'Connectez l’autre appareil à ce réseau, puis activez la réception sur '
          'l’un des deux.',
    ],
    DevicePlatform.macos => const [
      'Créez le point d’accès sur un téléphone : dans KATCHI sur Android, ou '
          'par Partage de connexion sur iPhone.',
      'Sur ce Mac, choisissez ce réseau dans le menu Wi-Fi.',
      'Revenez dans KATCHI et activez la réception sur l’un des deux.',
    ],
  };

  static const _dataWarning =
      'KATCHI n’utilise pas Internet, mais l’autre appareil pourrait alors '
      'consommer vos données mobiles pour ses autres applications.';
}

class _Active extends StatelessWidget {
  const _Active({required this.access, required this.onStop});

  final WifiAccess access;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: KatchiColors.nightMuted,
              ),
            ),
            SelectableText(
              value,
              textAlign: TextAlign.center,
              style: textTheme.titleLarge?.copyWith(height: 1.8),
            ),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EmptyState(
          icon: Icons.wifi_tethering_rounded,
          tone: StateTone.success,
          title: 'Point d’accès actif',
          message: 'Il s’arrête avec KATCHI, ou dès que vous le demandez.',
        ),
        line('Réseau Wi-Fi', access.ssid),
        line('Mot de passe', access.passphrase),
        FilledButton.icon(
          onPressed: () => context.go(AppDestination.receive.path),
          icon: const Icon(Icons.qr_code_rounded, size: 20),
          label: const Text('Afficher le QR Code'),
        ),
        const SizedBox(height: 10),
        TintedButton(
          icon: Icons.stop_circle_outlined,
          label: 'Arrêter le point d’accès',
          onPressed: onStop,
        ),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.title, required this.steps, this.note});

  final String title;
  final List<String> steps;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: textTheme.titleMedium),
        ),
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    '${index + 1}.',
                    style: textTheme.titleSmall?.copyWith(
                      color: KatchiColors.blue,
                    ),
                  ),
                ),
                Expanded(child: Text(step, style: textTheme.bodyMedium)),
              ],
            ),
          ),
        if (note case final note?)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(
              note,
              style: textTheme.bodySmall?.copyWith(
                color: KatchiColors.nightMuted,
              ),
            ),
          ),
      ],
    );
  }
}
