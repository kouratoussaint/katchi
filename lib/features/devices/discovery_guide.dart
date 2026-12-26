import '../../design_system/design_system.dart';
import 'devices_state.dart';

/// Ce que Tchi dit de la recherche, et le bouton qui permet d'avancer.
({TchiPose pose, String text, String? button}) discoveryGuide(
  DiscoveryState state, {
  bool canScan = false,
}) => switch (state) {
  DiscoveryIdle() => (
    pose: TchiPose.idle,
    text: 'Sur l’autre appareil, touchez Recevoir. Je m’occupe du reste.',
    button: 'Chercher',
  ),
  DiscoveryPermissionNeeded() => (
    pose: TchiPose.show,
    text:
        'J’ai besoin de votre accord pour voir les appareils proches. Sans '
        'question à l’écran, ouvrez Réglages, Confidentialité, Réseau local.',
    button: 'Réessayer',
  ),
  DiscoveryNoNetwork() when canScan => (
    pose: TchiPose.show,
    text:
        'Pas de Wi-Fi ici\u00A0? Votre proche touche Recevoir sur son téléphone '
        'Android, et vous scannez son code. Je relie les deux.',
    button: 'Réessayer',
  ),
  DiscoveryNoNetwork() => (
    pose: TchiPose.sad,
    text:
        'Pas de Wi-Fi ici. Mettez les deux appareils sur le même Wi-Fi, même '
        'sans Internet.',
    button: 'Réessayer',
  ),
  DiscoveryFailed() => (
    pose: TchiPose.sad,
    text: 'Je n’arrive pas à chercher. Vérifiez votre Wi-Fi.',
    button: 'Réessayer',
  ),
  DiscoveryResults(devices: [final device]) => (
    pose: TchiPose.yes,
    text: 'Voilà ${device.name}\u00A0!',
    button: null,
  ),
  DiscoveryResults(:final devices) when devices.isNotEmpty => (
    pose: TchiPose.yes,
    text: '${devices.length} appareils trouvés. Touchez le bon\u00A0!',
    button: null,
  ),
  DiscoveryResults(nearby: [final peer, ...]) => (
    pose: TchiPose.think,
    text:
        '${peer.name} est tout près, mais pas sur le même Wi-Fi. '
        'Reliez-les, puis réessayez.',
    button: 'Réessayer',
  ),
  DiscoveryResults(searching: true) => (
    pose: TchiPose.seek,
    text: 'Je cherche… Votre proche ouvre KATCHI et touche Recevoir.',
    button: null,
  ),
  DiscoveryResults() => (
    pose: TchiPose.think,
    text:
        'Je ne vois personne. Votre proche a bien touché Recevoir, sur le '
        'même Wi-Fi\u00A0?',
    button: 'Chercher encore',
  ),
};
