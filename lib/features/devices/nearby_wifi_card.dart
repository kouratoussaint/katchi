import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/device.dart';
import '../../core/name_parts.dart';
import '../../core/services.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../network/katchi_wifi.dart';
import '../../network/local_wifi.dart';
import 'nearby_wifi.dart';

/// Sur ordinateur : le Wi-Fi créé par le téléphone d'un proche, à rejoindre
/// d'un clic.
class NearbyWifiCard extends ConsumerWidget {
  const NearbyWifiCard({
    super.key,
    this.padding = EdgeInsets.zero,
    this.quiet = false,
  });

  /// Autour de la carte, seulement quand elle se montre.
  final EdgeInsets padding;

  /// Vrai si la personne s'en passe : ne pas insister après un refus.
  final bool quiet;

  static Future<void> _open(DevicePlatform platform, {required bool access}) =>
      launchUrl(
        Uri.parse(switch ((platform, access)) {
          (DevicePlatform.macos, true) =>
            'x-apple.systempreferences:com.apple.preference.security'
                '?Privacy_LocationServices',
          (DevicePlatform.macos, false) =>
            'x-apple.systempreferences:com.apple.wifi-settings-extension',
          (_, true) => 'ms-settings:privacy-location',
          (_, false) => 'ms-settings:network-wifi',
        }),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(nearbyWifiProvider);
    final hidden =
        state.joining == null &&
        state.failed == null &&
        state.networks.isEmpty &&
        state.sight != WifiSight.ask &&
        (state.sight != WifiSight.denied || quiet);
    if (hidden) return const SizedBox.shrink();
    final actions = ref.watch(nearbyWifiActionsProvider);
    final platform = ref.watch(devicePlatformProvider);
    final joining = state.joining;
    final failed = state.failed;

    final List<Widget> rows;
    if (joining != null) {
      rows = [_row(ref, joining, busy: true)];
    } else if (failed case (final network, final failure)) {
      final access = network.access;
      rows = [
        _Line(
          title: failure.message,
          detail:
              'Vous pouvez aussi choisir «\u00A0${access.ssid}\u00A0» dans les '
              'Wi-Fi de l’ordinateur. Mot de passe\u00A0: ${access.passphrase}',
          button: 'Réessayer',
          onPressed: () => actions.join(network),
          other: ('Ouvrir les Wi-Fi', () => _open(platform, access: false)),
        ),
      ];
    } else if (state.networks.isNotEmpty) {
      rows = [
        for (final network in state.networks.take(3))
          _row(
            ref,
            network,
            onPressed: () {
              ref.read(playSoundProvider)(KatchiSound.tap);
              actions.join(network);
            },
          ),
      ];
    } else if (state.sight == WifiSight.ask) {
      rows = [
        _Line(
          title: 'Un téléphone sans Wi-Fi\u00A0? Je peux rejoindre le sien.',
          detail:
              '${platform == DevicePlatform.macos ? 'Le Mac' : 'Windows'} '
              'demandera l’accès à la position\u00A0: c’est sa règle pour '
              'montrer les Wi-Fi. KATCHI ne la lit pas.',
          button: 'Autoriser',
          onPressed: actions.allow,
        ),
      ];
    } else {
      rows = [
        _Line(
          title: 'Je ne peux pas voir le Wi-Fi des téléphones.',
          detail:
              'Donnez l’accès à la position à KATCHI, ou choisissez à la main '
              'le Wi-Fi «\u00A0DIRECT-KA-KATCHI\u00A0». Mot de passe\u00A0: '
              'katchi, suivi de son numéro.',
          button: 'Donner l’accès',
          onPressed: () => _open(platform, access: true),
          other: ('Ouvrir les Wi-Fi', () => _open(platform, access: false)),
        ),
      ];
    }
    return Padding(
      padding: padding,
      child: KatchiCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }

  static Widget _row(
    WidgetRef ref,
    KatchiWifi network, {
    bool busy = false,
    VoidCallback? onPressed,
  }) {
    final owner = ref.watch(wifiOwnerProvider(network));
    final name = owner == null ? null : splitDeviceName(owner).title;
    return _Line(
      title: busy
          ? 'Connexion au Wi-Fi ${name == null ? network.title : 'de $name'}…'
          : name ?? 'Wi-Fi ${network.title}',
      detail: busy
          ? 'Quelques secondes.'
          : name == null
          ? 'Créé par un téléphone, pour partager avec vous'
          : 'Wi-Fi ${network.title}, créé pour partager avec vous',
      button: busy ? null : 'Se connecter',
      semantics: 'Se connecter au Wi-Fi ${name ?? network.title}',
      onPressed: onPressed,
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.title,
    required this.detail,
    required this.button,
    required this.onPressed,
    this.semantics,
    this.other,
  });

  final String title;
  final String detail;

  /// Nul pendant l'attente.
  final String? button;
  final String? semantics;
  final VoidCallback? onPressed;
  final (String, VoidCallback)? other;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final other = this.other;
    final button = switch (this.button) {
      final label? => FilledButton(
        onPressed: onPressed,
        child: Text(label, semanticsLabel: semantics),
      ),
      null => const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
      ),
    };
    final below =
        other != null || MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.wifi_rounded, size: 26, color: palette.accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: textTheme.titleSmall),
                    Text(
                      detail,
                      style: textTheme.bodySmall?.copyWith(color: palette.soft),
                    ),
                  ],
                ),
              ),
              if (!below) ...[const SizedBox(width: 12), button],
            ],
          ),
          if (below) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              children: [
                if (other case (final label, final open)?)
                  TextButton(onPressed: open, child: Text(label)),
                button,
              ],
            ),
          ],
        ],
      ),
    );
  }
}
