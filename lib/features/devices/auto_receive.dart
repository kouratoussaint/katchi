import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../receive/receive_state.dart';
import 'trusted_state.dart';

typedef SetAutoReceive = Future<void> Function(Device device, bool auto);

/// Donne à un appareil retenu le droit d'envoyer sans demander, ou le retire.
final setAutoReceiveProvider = Provider<SetAutoReceive>(
  (ref) => (device, auto) async {
    await ref.read(trustedPeersProvider.notifier).setAuto(device.id, auto);
    if (!auto) return;
    // Sans attendre la prochaine ouverture.
    final receive = ref.read(receiveControllerProvider.notifier);
    if (!receive.isActive) await receive.start();
  },
);
