import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:wakelock_plus/wakelock_plus.dart';

import '../network/discovery/service_discovery.dart';
import '../network/local_network.dart';
import '../network/pairing/pairing_client.dart';
import '../security/secret_store.dart';
import '../storage/outgoing_files.dart';
import '../storage/received_files.dart';
import '../storage/system_storage.dart';
import 'device_name.dart';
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

/// Nom donné à l'ordinateur ou au téléphone par son propriétaire.
final systemDeviceNameProvider = FutureProvider<String>(
  (ref) => systemDeviceName(ref.watch(devicePlatformProvider)),
);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final outgoingFilesProvider = Provider<OutgoingFiles>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.android
      ? const AndroidOutgoingFiles()
      : const SystemOutgoingFiles(),
);

final receivedFilesProvider = FutureProvider<ReceivedFiles>(
  (ref) => systemReceivedFiles(ref.watch(devicePlatformProvider)),
);

/// Empêche la mise en veille pendant un transfert.
final keepAwakeProvider = Provider<Future<void> Function(bool)>(
  (ref) => (enabled) async {
    try {
      await WakelockPlus.toggle(enable: enabled);
    } on Object {
      // Sans effet sur le transfert, sauf si l'appareil s'endort.
    }
  },
);
