import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/device.dart';
import '../core/services.dart';
import '../features/devices/devices_state.dart';
import '../features/receive/receive_state.dart';
import '../features/transfers/transfers_state.dart';

/// Sur téléphone, arrête réseau et visibilité quand KATCHI passe en arrière-
/// plan, puis les rétablit au retour. Les systèmes mobiles couperaient de
/// toute façon ces connexions sans prévenir. Un transfert en cours n'est pas
/// arrêté : le système le laisse souvent finir, surtout sur Android.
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

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onPause: _pause,
      onResume: _resume,
      onHide: _hide,
      onShow: _show,
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  /// Sur ordinateur, fenêtre fermée ou réduite : inutile de chercher sans fin.
  /// La réception continue, elle.
  void _hide() {
    if (ref.read(devicePlatformProvider).isMobile) return;
    final discovery = ref.read(discoveryControllerProvider.notifier);
    if (ref.read(transferControllerProvider.notifier).isBusy) return;
    _resumeDiscovery = discovery.isActive;
    if (_resumeDiscovery) discovery.stop();
  }

  void _show() {
    if (ref.read(devicePlatformProvider).isMobile || !_resumeDiscovery) return;
    _resumeDiscovery = false;
    ref.read(discoveryControllerProvider.notifier).start();
  }

  void _pause() {
    if (!ref.read(devicePlatformProvider).isMobile) return;
    final discovery = ref.read(discoveryControllerProvider.notifier);
    final receive = ref.read(receiveControllerProvider.notifier);
    if (ref.read(transferControllerProvider.notifier).isBusy) {
      _keptRunning = true;
      return;
    }
    _resumeDiscovery = discovery.isActive;
    _resumeReceiving = receive.isActive;
    if (_resumeDiscovery) discovery.stop();
    if (_resumeReceiving) receive.suspend();
  }

  void _resume() {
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
