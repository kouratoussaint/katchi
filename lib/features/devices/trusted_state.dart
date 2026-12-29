import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_models.dart';
import '../../security/handshake.dart';
import '../../storage/local_store.dart';
import '../pairing/pairing_state.dart';
import 'devices_state.dart';

/// Appareils dont l'association est conservée. L'accord reste demandé à chaque
/// envoi, sauf pour ceux que la personne a dits de confiance.
class TrustedPeersController extends Notifier<List<TrustedPeer>> {
  @override
  List<TrustedPeer> build() =>
      ref.watch(localStoreProvider).value?.trusted() ?? const [];

  bool contains(String id) =>
      state.any((trusted) => trusted.paired.device.id == id);

  /// Vrai si [peer] peut envoyer sans demander. L'empreinte retenue fait foi,
  /// pas seulement l'identifiant.
  bool sendsFreely(PairedDevice peer) => state.any(
    (trusted) =>
        trusted.auto &&
        trusted.paired.device.id == peer.device.id &&
        constantTimeEquals(trusted.paired.fingerprint, peer.fingerprint),
  );

  Future<void> setAuto(String id, bool auto) async {
    final store = await ref.read(localStoreProvider.future);
    store.setAuto(id, auto);
    if (ref.mounted) state = store.trusted();
  }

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
      TrustedDevice(
        device: trusted.paired.device,
        since: trusted.since,
        auto: trusted.auto,
      ),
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
