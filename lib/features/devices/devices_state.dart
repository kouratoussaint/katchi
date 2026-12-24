import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';

sealed class DiscoveryState {
  const DiscoveryState();
}

/// La découverte n'est pas livrée dans cette version.
class DiscoveryUnavailable extends DiscoveryState {
  const DiscoveryUnavailable();
}

class DiscoveryPermissionNeeded extends DiscoveryState {
  const DiscoveryPermissionNeeded();
}

class DiscoveryNoNetwork extends DiscoveryState {
  const DiscoveryNoNetwork();
}

class DiscoveryFailed extends DiscoveryState {
  const DiscoveryFailed();
}

/// Appareils joignables, avec preuve de connectivité pour chacun.
class DiscoveryResults extends DiscoveryState {
  const DiscoveryResults({required this.devices, required this.searching});

  final List<Device> devices;
  final bool searching;
}

class DeviceActions {
  const DeviceActions({
    required this.search,
    required this.requestPermission,
    required this.forget,
  });

  final VoidCallback search;
  final VoidCallback requestPermission;
  final ValueChanged<TrustedDevice> forget;
}

final discoveryProvider = Provider<DiscoveryState>(
  (ref) => const DiscoveryUnavailable(),
);

final trustedDevicesProvider = Provider<List<TrustedDevice>>((ref) => const []);

/// Nul tant que la découverte n'est pas livrée (Lot 03).
final deviceActionsProvider = Provider<DeviceActions?>((ref) => null);
