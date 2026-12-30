import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import '../../network/pairing/rescue_code.dart';
import '../pairing/pairing_sheet.dart';
import '../pairing/pairing_state.dart';
import '../pairing/rescue_sheet.dart';
import '../send/send_state.dart';
import 'hotspot_state.dart';
import 'receive_state.dart';

/// Quand les deux appareils ne se trouvent pas : code de secours, puis Wi-Fi
/// créé par KATCHI ou par le téléphone.
class HelpPage extends ConsumerWidget {
  const HelpPage({super.key, required this.from});

  /// Écran où revenir.
  final String from;

  bool get _receiving => from == AppDestination.receive.path;

  Future<void> _enterCode(BuildContext context, WidgetRef ref) async {
    final found = await askForRescueCode(context);
    if (found == null || !context.mounted) return;
    final (address, port) = found;
    final send = ref.read(sendActionsProvider)?.enterCode;
    final sending = from.startsWith(AppDestination.send.path);
    context.go(from);
    if (sending && send != null) {
      send(address, port);
    } else {
      await ref
          .read(pairingControllerProvider.notifier)
          .pairWithAddress(address, port);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final hotspot = ref.watch(hotspotStateProvider);
    final actions = ref.watch(hotspotActionsProvider);
    final platform = ref.watch(devicePlatformProvider);
    final receive = ref.watch(receiveStateProvider);

    final rescue = Section(
      title: _receiving ? 'Votre code de secours' : 'Son code de secours',
      child: KatchiCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _receiving
                  ? 'Dictez-le à votre proche : il le tape dans Envoyer, '
                        '«\u00A0Besoin d’aide\u00A0?\u00A0».'
                  : 'Demandez-le à votre proche : il est dans Recevoir, '
                        '«\u00A0Besoin d’aide\u00A0?\u00A0».',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            if (!_receiving)
              FilledButton(
                onPressed: () => _enterCode(context, ref),
                child: const Text('Taper son code'),
              )
            else if (receive is ReceiveReady)
              for (final address in receive.addresses.take(2))
                SelectableText(
                  rescueCode(address, receive.port),
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(letterSpacing: 2),
                )
            else
              Text(
                'Il s’affichera ici quand je pourrai écouter.',
                textAlign: TextAlign.center,
                style: textTheme.titleSmall,
              ),
          ],
        ),
      ),
    );

    final wifi = Section(
      title: hotspot is HotspotOn
          ? 'Le Wi-Fi KATCHI est prêt'
          : 'Pas le même Wi-Fi\u00A0?',
      child: KatchiCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Le code scanné par l'autre contient ce Wi-Fi : c'est donc
            // l'appareil qui reçoit qui le crée.
            if (_receiving && actions != null)
              ..._hotspot(context, hotspot, actions)
            else
              _Steps(_steps(platform)),
          ],
        ),
      ),
    );

    return KatchiPage(
      title: 'Besoin d’aide\u00A0?',
      onBack: () => context.go(from),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: MaxWidth(
            480,
            child: TchiGuide(
              pose: switch (hotspot) {
                HotspotStarting() => TchiPose.wait,
                HotspotFailed() => TchiPose.sad,
                HotspotOn() => TchiPose.yes,
                _ => TchiPose.show,
              },
              text: switch (hotspot) {
                HotspotStarting() =>
                  'Je crée un Wi-Fi rien que pour vous deux. Si Android pose '
                      'une question, acceptez.',
                HotspotFailed(:final failure) => failure.message,
                HotspotOn() => 'Votre proche n’a plus qu’à scanner mon code.',
                _ => 'Pas de panique, il y a toujours une solution.',
              },
              size: 104,
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (context.isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: rescue),
              const SizedBox(width: 24),
              Expanded(child: wifi),
            ],
          )
        else ...[
          if (_receiving && actions != null) ...[
            wifi,
            const SizedBox(height: 22),
            rescue,
          ] else ...[
            rescue,
            const SizedBox(height: 22),
            wifi,
          ],
        ],
      ],
    );
  }

  List<Widget> _hotspot(
    BuildContext context,
    HotspotState state,
    HotspotActions actions,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return switch (state) {
      HotspotOn(:final access) => [
        WifiCard(name: access.ssid, password: access.passphrase),
        const SizedBox(height: 8),
        Text(
          'Un ordinateur le trouve tout seul dans KATCHI. Sur iPhone, '
          'choisissez-le dans Réglages, Wi-Fi.',
          textAlign: TextAlign.center,
          style: textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () => context.go(from),
          child: const Text('Montrer mon code'),
        ),
        const SizedBox(height: 10),
        if (access.fast)
          TextButton(
            onPressed: actions.widen,
            child: const Text('L’autre appareil ne le voit pas\u00A0?'),
          ),
        TextButton(
          onPressed: actions.stop,
          child: const Text('Éteindre ce Wi-Fi'),
        ),
      ],
      _ => [
        Text(
          'Sans aucun Wi-Fi, j’en crée un tout seul. Si vos deux appareils '
          'sont sur des Wi-Fi différents, demandez-le-moi ici. Il ne passe '
          'pas par Internet et n’utilise pas votre forfait.',
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: state is HotspotStarting ? null : actions.start,
          child: Text(switch (state) {
            HotspotStarting() => 'Création en cours…',
            HotspotFailed() => 'Réessayer',
            _ => 'Créer le Wi-Fi KATCHI',
          }),
        ),
      ],
    };
  }

  static List<String> _steps(DevicePlatform platform) => [
    'Votre proche a un téléphone Android\u00A0? Il touche Recevoir. Sans aucun '
        'Wi-Fi, son téléphone en crée un tout seul. S’il est déjà sur un '
        'autre Wi-Fi, il touche «\u00A0Créer un Wi-Fi\u00A0».',
    platform.isMobile
        ? 'Scannez ensuite le code affiché sur son écran.'
        : 'Son Wi-Fi apparaît ici, dans KATCHI. Touchez «\u00A0Se '
              'connecter\u00A0».',
    switch (platform) {
      DevicePlatform.android =>
        'Sinon, allumez le partage de connexion dans les réglages de ce '
            'téléphone, et connectez-y l’autre appareil.',
      DevicePlatform.ios =>
        'Sinon, allumez Réglages, Partage de connexion, «\u00A0Autoriser d’autres '
            'utilisateurs\u00A0», et connectez-y l’autre appareil.',
      DevicePlatform.windows || DevicePlatform.macos =>
        'Sinon, allumez le partage de connexion sur un téléphone, et '
            'connectez-y cet ordinateur.',
    },
    'Revenez ici et réessayez. KATCHI n’utilise pas Internet, mais vos '
        'autres applications pourraient s’en servir.',
  ];
}

class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    '${index + 1}',
                    style: textTheme.titleMedium?.copyWith(
                      color: context.palette.accent,
                    ),
                  ),
                ),
                Expanded(child: Text(step, style: textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}
