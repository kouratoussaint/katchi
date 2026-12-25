import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_models.dart';
import '../../storage/local_store.dart';
import '../pairing/pairing_state.dart';
import 'devices_state.dart';

/// Appareils dont l'association est conservée. Leur accord reste demandé à
/// chaque envoi.
class TrustedPeersController extends Notifier<List<TrustedPeer>> {
  @override
  List<TrustedPeer> build() =>
      ref.watch(localStoreProvider).value?.trusted() ?? const [];

  bool contains(String id) =>
      state.any((trusted) => trusted.paired.device.id == id);

  Future<void> trust(PairedDevice paired) async {
    final store = await ref.read(localStoreProvider.future);
    store.trust(paired, ref.read(clockProvider)());
    if (ref.mounted) state = store.trusted();
  }

  Future<void> forget(String id) async {
    final store = await ref.read(localStoreProvider.future);
    store.forget(id);
    if (ref.mounted) state = store.trusted();
  }
}

final trustedPeersProvider =
    NotifierProvider<TrustedPeersController, List<TrustedPeer>>(
      TrustedPeersController.new,
    );

final trustedDevicesProvider = Provider<List<TrustedDevice>>(
  (ref) => [
    for (final trusted in ref.watch(trustedPeersProvider))
      TrustedDevice(device: trusted.paired.device, since: trusted.since),
  ],
);

/// Retire la confiance, et l'association en cours avec.
final forgetDeviceProvider = Provider<ValueChanged<TrustedDevice>>(
  (ref) => (trusted) {
    ref.read(pairedDevicesProvider.notifier).remove(trusted.device);
    ref.read(discoveryControllerProvider.notifier).forget(trusted.device);
    ref.read(trustedPeersProvider.notifier).forget(trusted.device.id);
  },
);
