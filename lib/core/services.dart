import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/discovery/service_discovery.dart';
import '../network/local_network.dart';
import '../network/pairing/pairing_client.dart';
import '../security/secret_store.dart';
import 'models/device.dart';

/// Accès au système et au réseau, remplaçables dans les tests.
final secretStoreProvider = Provider<SecretStore>(
  (ref) => const SystemSecretStore(),
);

final localNetworkProvider = Provider<LocalNetwork>(
  (ref) => const SystemLocalNetwork(),
);

final serviceDiscoveryProvider = Provider<ServiceDiscovery>(
  (ref) => const BonsoirServiceDiscovery(),
);

final pairingClientProvider = Provider<PairingClient>(
  (ref) => const PairingClient(),
);

final devicePlatformProvider = Provider<DevicePlatform>(
  (ref) => switch (Platform.operatingSystem) {
    'android' => DevicePlatform.android,
    'ios' => DevicePlatform.ios,
    'macos' => DevicePlatform.macos,
    _ => DevicePlatform.windows,
  },
);

/// Nom donné à l'ordinateur ou au téléphone par le système.
final systemDeviceNameProvider = Provider<String>(
  (ref) => Platform.localHostname,
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
