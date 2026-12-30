import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/device.dart';
import '../core/preferences.dart';
import '../core/services.dart';
import '../core/stand_by.dart';
import '../features/devices/devices_state.dart';
import '../features/devices/local_device.dart';
import '../features/devices/trusted_state.dart';
import '../features/groups/group_share_state.dart';
import '../features/groups/groups_state.dart';
import '../features/receive/receive_state.dart';
import '../features/transfers/transfers_state.dart';

/// Quand KATCHI passe en arrière-plan sur un téléphone :
/// - Android : s'il recevait, il reste à l'écoute avec une notification
///   visible, sauf réglage contraire ;
/// - iPhone : réseau et visibilité s'arrêtent, puis reviennent au retour. Le
///   système couperait de toute façon ces connexions sans prévenir.
///
/// Un transfert en cours n'est jamais arrêté d'ici.
class NetworkLifecycle extends ConsumerStatefulWidget {
  const NetworkLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<NetworkLifecycle> createState() => _NetworkLifecycleState();
}

class _NetworkLifecycleState extends ConsumerState<NetworkLifecycle> {
  late final AppLifecycleListener _listener;
  bool _resumeDiscovery = false;
  bool _resumeReceiving = false;
  bool _keptRunning = false;

  /// Vrai tant qu'Android garde KATCHI à l'écoute hors de l'écran.
  bool _standing = false;
  StreamSubscription<void>? _stopped;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onPause: _pause,
      onResume: _resume,
      onHide: _hide,
      onShow: _show,
    );
    _stopped = ref.read(standByProvider)?.stopped.listen((_) => _silence());
    // Suivis en permanence : un membre du groupe peut arriver à tout moment.
    ref
      ..listenManual(groupsProvider, (_, _) {})
      ..listenManual(groupShareProvider, (_, _) {});
    unawaited(_openToOthers());
  }

  /// Un appareil de confiance envoie sans demander, et un groupe peut partager
  /// à tout moment : KATCHI les attend dès l'ouverture. Jamais de Wi-Fi créé
  /// ainsi, sans geste de la personne.
  Future<void> _openToOthers() async {
    try {
      await ref.read(localStoreProvider.future);
      if (!mounted) return;
      final receive = ref.read(receiveControllerProvider.notifier);
      if (receive.isActive) return;
      var expected = ref
          .read(trustedPeersProvider)
          .any((trusted) => trusted.auto);
      if (!expected &&
          ref.read(localStoreProvider).value!.groups().isNotEmpty) {
        await ref.read(localDeviceProvider.future);
        if (!mounted) return;
        expected = ref.read(groupsProvider).isNotEmpty;
      }
      if (expected && !receive.isActive) await receive.start();
    } on Object {
      // La personne pourra toujours toucher Recevoir.
    }
  }

  @override
  void dispose() {
    _listener.dispose();
    unawaited(_stopped?.cancel());
    super.dispose();
  }

  /// Sur ordinateur, fenêtre fermée ou réduite : inutile de chercher sans fin.
  /// La réception continue, elle.
  void _hide() {
    if (ref.read(devicePlatformProvider).isMobile) return;
    final discovery = ref.read(discoveryControllerProvider.notifier);
    if (_isSharing) return;
    _resumeDiscovery = discovery.isActive;
    if (_resumeDiscovery) discovery.stop();
  }

  void _show() {
    if (ref.read(devicePlatformProvider).isMobile || !_resumeDiscovery) return;
    _resumeDiscovery = false;
    ref.read(discoveryControllerProvider.notifier).start();
  }

  bool get _isSharing =>
      ref.read(transferControllerProvider.notifier).isBusy ||
      ref.read(groupShareProvider) != null;

  Future<void> _standBy(StandBy standBy) async {
    _standing = true;
    final share = ref.read(groupShareProvider);
    final started = share == null
        ? await standBy.begin(
            'KATCHI est prêt à recevoir',
            'Vos proches peuvent vous envoyer des fichiers.',
          )
        : await standBy.begin(
            'Partage ouvert avec ${share.group.name}',
            'Ceux qui arrivent recevront aussi les fichiers.',
          );
    // Déjà revenu, ou refusé par le système.
    if (!started && mounted && _standing) {
      _standing = false;
      _suspend();
    }
  }

  /// « Arrêter », dans la notification : plus rien n'écoute, jusqu'au retour.
  void _silence() {
    if (!mounted || !_standing) return;
    _standing = false;
    if (ref.read(transferControllerProvider.notifier).isBusy) {
      _keptRunning = true;
      return;
    }
    unawaited(ref.read(groupShareControllerProvider.notifier).close());
    _suspend();
  }

  void _pause() {
    if (!ref.read(devicePlatformProvider).isMobile) return;
    final standBy = ref.read(standByProvider);
    final receiving =
        ref.read(preferencesProvider).background &&
        ref.read(receiveControllerProvider.notifier).isRunning;
    if (standBy != null &&
        (receiving || ref.read(groupShareProvider) != null)) {
      final discovery = ref.read(discoveryControllerProvider.notifier);
      _resumeDiscovery = discovery.isActive && !_isSharing;
      if (_resumeDiscovery) discovery.stop();
      unawaited(_standBy(standBy));
      return;
    }
    _suspend();
  }

  void _suspend() {
    final discovery = ref.read(discoveryControllerProvider.notifier);
    final receive = ref.read(receiveControllerProvider.notifier);
    if (_isSharing) {
      _keptRunning = true;
      return;
    }
    _resumeDiscovery = _resumeDiscovery || discovery.isActive;
    _resumeReceiving = receive.isActive;
    if (_resumeDiscovery) discovery.stop();
    if (_resumeReceiving) receive.suspend();
  }

  void _resume() {
    if (_standing) {
      // Tout a continué : seule la recherche reprend.
      _standing = false;
      unawaited(ref.read(standByProvider)?.end());
      if (_resumeDiscovery) {
        ref.read(discoveryControllerProvider.notifier).start();
      }
      _resumeDiscovery = false;
      return;
    }
    if (_keptRunning) {
      _keptRunning = false;
      final transfers = ref.read(transferControllerProvider.notifier);
      // iOS ferme les connexions sans prévenir ; ailleurs, elles survivent.
      final alive = ref.read(devicePlatformProvider) != DevicePlatform.ios;
      if (transfers.isBusy && alive && !transfers.isInterrupted) return;
      // Le système a pu fermer ces connexions pendant l'absence.
      _resumeDiscovery = ref
          .read(discoveryControllerProvider.notifier)
          .isActive;
      _resumeReceiving = ref.read(receiveControllerProvider.notifier).isActive;
    }
    if (_resumeDiscovery) {
      ref.read(discoveryControllerProvider.notifier).start();
    }
    if (_resumeReceiving) ref.read(receiveControllerProvider.notifier).start();
    _resumeDiscovery = _resumeReceiving = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
