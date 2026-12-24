import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/transfer.dart';

sealed class ReceiveState {
  const ReceiveState();
}

/// Réception arrêtée, ou pas encore livrée.
class ReceiveInactive extends ReceiveState {
  const ReceiveInactive();
}

class ReceivePermissionNeeded extends ReceiveState {
  const ReceivePermissionNeeded();
}

class ReceiveNoNetwork extends ReceiveState {
  const ReceiveNoNetwork();
}

/// L'appareil est réellement visible sur le réseau sous [deviceName].
class ReceiveReady extends ReceiveState {
  const ReceiveReady(this.deviceName);

  final String deviceName;
}

class ReceiveActions {
  const ReceiveActions({
    required this.start,
    required this.stop,
    required this.requestPermission,
    required this.accept,
    required this.refuse,
  });

  final VoidCallback start;
  final VoidCallback stop;
  final VoidCallback requestPermission;
  final ValueChanged<IncomingRequest> accept;
  final ValueChanged<IncomingRequest> refuse;
}

final receiveStateProvider = Provider<ReceiveState>(
  (ref) => const ReceiveInactive(),
);

final incomingRequestsProvider = Provider<List<IncomingRequest>>(
  (ref) => const [],
);

/// Nul tant que la réception n'est pas livrée (Lot 04).
final receiveActionsProvider = Provider<ReceiveActions?>((ref) => null);
