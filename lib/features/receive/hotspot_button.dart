import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import 'hotspot_state.dart';

/// Crée le Wi-Fi de KATCHI, ou l'éteint.
class HotspotButton extends ConsumerWidget {
  const HotspotButton({super.key});

  /// « Wi-Fi » qui ne se coupe pas en fin de ligne.
  static const _wifi = 'Wi\u2060-\u2060Fi';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(hotspotStateProvider);
    final actions = ref.watch(hotspotActionsProvider);
    return switch (state) {
      HotspotOn() => SoftButton(
        label: 'Éteindre le $_wifi',
        onPressed: actions?.stop,
      ),
      HotspotStarting() => const SoftButton(
        label: 'Création…',
        onPressed: null,
      ),
      _ => SoftButton(label: 'Créer un $_wifi', onPressed: actions?.start),
    };
  }
}

/// L'aide, quand le bas de l'écran sert à autre chose.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => HeaderButton(
    icon: Icons.question_mark_rounded,
    tooltip: 'Besoin d’aide\u00A0?',
    onPressed: onPressed,
  );
}

/// Ce que Tchi dit du Wi-Fi créé d'ici, côté envoi. Nul s'il n'y en a pas.
({TchiPose pose, String text, String? button})? hotspotGuide(
  HotspotState state, {
  required bool offline,
}) => switch (state) {
  HotspotOn(:final katchi) => (
    pose: TchiPose.hear,
    text: katchi == null
        ? 'Wi-Fi ${state.access.ssid} créé, mot de passe '
              '${state.access.passphrase}. Votre proche le rejoint, puis '
              'touche Recevoir.'
        : 'Mon Wi-Fi ${katchi.title} est prêt. Sur l’ordinateur, ouvrez '
              'KATCHI, Recevoir, puis «\u00A0Se connecter\u00A0».',
    button: null,
  ),
  HotspotStarting() => (
    pose: TchiPose.wait,
    text:
        'Je crée un Wi-Fi pour vous deux. Si Android pose une question, '
        'acceptez.',
    button: null,
  ),
  HotspotFailed(:final failure) => (
    pose: TchiPose.sad,
    text: failure.message,
    button: null,
  ),
  HotspotOff() when offline => (
    pose: TchiPose.show,
    text:
        'Pas de Wi-Fi ici. Scannez le code de votre proche, ou créez un Wi-Fi '
        'pour son ordinateur.',
    button: 'Réessayer',
  ),
  HotspotOff() => null,
};
