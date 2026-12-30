import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../network/discovery/service_discovery.dart';
import '../network/discovery/bluetooth_discovery.dart';
import '../network/local_network.dart';
import '../network/katchi_wifi.dart';
import '../network/local_wifi.dart';
import '../network/windows_wifi.dart';
import '../network/pairing/pairing_client.dart';
import '../security/secret_store.dart';
import '../storage/app_library.dart';
import '../storage/local_store.dart';
import '../storage/media_library.dart';
import '../storage/outgoing_files.dart';
import '../storage/android_hash.dart';
import '../storage/previews.dart';
import '../transfer/engine/hash_worker.dart';
import '../storage/received_files.dart';
import '../storage/system_storage.dart';
import 'activity.dart';
import 'background.dart';
import 'device_name.dart';
import 'incoming_share.dart';
import 'menu_bar.dart';
import 'models/device.dart';
import 'notifications.dart';
import 'stand_by.dart';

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

/// Historique et appareils de confiance.
final localStoreProvider = FutureProvider<LocalStore>((ref) async {
  LocalStore store;
  try {
    final folder = await getApplicationSupportDirectory();
    store = LocalStore.open(File('${folder.path}/katchi.db'));
  } on Object {
    store = LocalStore.temporary();
  }
  ref.onDispose(store.close);
  return store;
});

final notificationsProvider = Provider<SystemNotifications>(
  (ref) => LocalNotifications(),
);

/// Vrai si KATCHI est au premier plan : l'écran suffit alors.
final appVisibleProvider = Provider<bool Function()>(
  (ref) => () {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  },
);

/// Vrai si la fenêtre se voit, même derrière une autre application active.
final windowShownProvider = Provider<bool Function()>(
  (ref) =>
      () => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached => false,
        _ => true,
      },
);

final transferBackgroundProvider = Provider<TransferBackground>(
  (ref) => const SystemTransferBackground(),
);

final activityProvider = Provider<Activity>(
  (ref) => Activity(
    ref.watch(transferBackgroundProvider),
    ref.watch(keepAwakeProvider),
  ),
);

/// Nul là où le système coupe KATCHI dès que son écran disparaît, et sur
/// ordinateur, où il reste ouvert.
final standByProvider = Provider<StandBy?>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.android
      ? AndroidStandBy()
      : null,
);

final localWifiProvider = Provider<LocalWifi>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.windows
      ? const WindowsWifi()
      : SystemLocalWifi(),
);

final groupNetworkProvider = Provider<GroupNetwork>(
  (ref) => const GroupNetwork(),
);

final bluetoothDiscoveryProvider = Provider<BluetoothDiscovery>(
  (ref) => const SystemBluetoothDiscovery(),
);

/// Nulle là où le système ne laisse pas KATCHI montrer les médias : son propre
/// sélecteur est alors proposé.
final mediaLibraryProvider = Provider<MediaLibrary?>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.android
      ? const AndroidMediaLibrary()
      : null,
);

/// Contrôle des fichiers par le système, plus rapide.
final fileHashProvider = Provider<FileHashFactory>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.android
      ? AndroidHash.start
      : HashWorker.start,
);

/// Première page, image de vidéo, pochette.
final previewsProvider = Provider<Previews?>(
  (ref) => SystemPreviews(ref.watch(devicePlatformProvider)),
);

/// Nulle hors d'Android.
final appLibraryProvider = Provider<AppLibrary?>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.android
      ? const AndroidAppLibrary()
      : null,
);

/// Nul là où aucune autre application ne peut confier de fichier à KATCHI.
final incomingShareProvider = Provider<IncomingShare?>(
  (ref) => switch (ref.watch(devicePlatformProvider)) {
    DevicePlatform.android || DevicePlatform.macos => SystemIncomingShare(),
    _ => null,
  },
);

/// Barre du haut du Mac. Nulle ailleurs.
final menuBarProvider = Provider<MenuBar?>(
  (ref) => ref.watch(devicePlatformProvider) == DevicePlatform.macos
      ? SystemMenuBar()
      : null,
);
