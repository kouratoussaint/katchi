import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/share_group.dart';
import '../../core/services.dart';
import '../../network/local_wifi.dart';
import '../../network/pairing/pairing_models.dart';
import '../../storage/local_store.dart';
import '../devices/devices_state.dart';
import '../devices/local_device.dart';
import '../devices/trusted_state.dart';
import '../groups/groups_state.dart';

sealed class PairingState {
  const PairingState();
}

class PairingIdle extends PairingState {
  const PairingIdle();
}

class PairingConnecting extends PairingState {
  const PairingConnecting();
}

/// Celui qui demande la connexion montre un code ; celui qui la reçoit le tape.
class PairingCode extends PairingState {
  const PairingCode({
    required this.peer,
    this.code,
    this.retry = false,
    this.checking = false,
  });

  final Device peer;

  /// Code à dicter. Nul si c'est ici qu'il faut le taper.
  final String? code;

  /// Vrai si le code précédent a été mal tapé.
  final bool retry;

  /// Vrai pendant la vérification du code tapé.
  final bool checking;
}

class PairingSucceeded extends PairingState {
  const PairingSucceeded(this.peer, {this.trusted = false, this.group});

  final Device peer;

  /// Vrai si l'appareil est déjà de confiance : il n'y a rien à demander.
  final bool trusted;

  /// Groupe qui vient d'être rejoint, s'il s'agissait d'un groupe.
  final ShareGroup? group;
}

/// Cet appareil doit d'abord rejoindre le point d'accès de l'autre, et le
/// système n'a pas permis à KATCHI de le faire.
class PairingNeedsWifi extends PairingState {
  const PairingNeedsWifi({required this.access, required this.qrData});

  final WifiAccess access;

  /// À relire une fois le réseau rejoint.
  final String qrData;
}

class PairingFailed extends PairingState {
  const PairingFailed(this.failure);

  final PairingFailure failure;
}

/// Appareils associés : ceux de confiance, et ceux de cette ouverture.
class PairedDevicesController extends Notifier<Map<String, PairedDevice>> {
  @override
  Map<String, PairedDevice> build() {
    ref.listen(trustedPeersProvider, (_, trusted) => _addTrusted(trusted));
    final trusted = ref.read(trustedPeersProvider);
    for (final peer in trusted) {
      _remember(peer.paired);
    }
    return {for (final peer in trusted) peer.paired.device.id: peer.paired};
  }

  void _addTrusted(List<TrustedPeer> trusted) {
    final added = [
      for (final peer in trusted)
        if (!state.containsKey(peer.paired.device.id)) peer.paired,
    ];
    if (added.isEmpty) return;
    added.forEach(_remember);
    state = {...state, for (final paired in added) paired.device.id: paired};
  }

  void _remember(PairedDevice paired) =>
      ref.read(discoveryControllerProvider.notifier).remember(paired);

  void add(PairedDevice paired) => state = {...state, paired.device.id: paired};

  void remove(Device device) => state = {...state}..remove(device.id);
}

final pairedDevicesProvider =
    NotifierProvider<PairedDevicesController, Map<String, PairedDevice>>(
      PairedDevicesController.new,
    );

/// Identifiants des appareils reliés, un par un ou par un groupe.
final pairedIdsProvider = Provider<Set<String>>(
  (ref) => ref.watch(knownPeersProvider).keys.toSet(),
);

class _WifiNeeded implements Exception {
  const _WifiNeeded(this.state);

  final PairingNeedsWifi state;
}

/// Déroulé d'une association, qu'elle vienne d'ici ou de l'autre appareil.
class PairingController extends Notifier<PairingState> {
  PendingCode? _pending;
  Completer<void>? _closed;

  /// Choix fait pendant l'échange du code : retenir l'appareil ou non. Nul si
  /// la question reste à poser.
  bool? _remember;

  /// Identifie la tentative en cours : le résultat d'une tentative quittée par
  /// l'utilisateur ne doit plus rien afficher.
  int _attempt = 0;

  @override
  PairingState build() => const PairingIdle();

  Future<Device?> pairWithQr(String text) => _run((local) async {
    final payload = QrPayload.parse(text);
    Future<PairedDevice> connect() => payload.group == null
        ? ref.read(pairingClientProvider).pairWithQr(local, payload)
        : ref.read(groupsControllerProvider.notifier).join(payload);
    final access = payload.wifi;
    if (access == null) return connect();
    // Déjà sur ce réseau, ou un autre réseau commun : rien à rejoindre.
    if (await _sharesNetworkWith(payload.addresses)) {
      try {
        return await connect();
      } on PairingException catch (error) {
        if (error.failure != PairingFailure.unreachable) rethrow;
      }
    }
    final wifi = ref.read(localWifiProvider);
    try {
      if (!await wifi.canJoin()) {
        throw const WifiException(WifiFailure.unsupported);
      }
      await wifi.join(access);
    } on WifiException {
      throw _WifiNeeded(PairingNeedsWifi(access: access, qrData: text));
    }
    return connect();
  }, group: _groupOf(text));

  static String? _groupOf(String text) {
    try {
      return QrPayload.parse(text).group?.$1;
    } on PairingException {
      return null;
    }
  }

  /// Mêmes trois premiers nombres : un indice, vérifié par la connexion.
  Future<bool> _sharesNetworkWith(List<String> addresses) async {
    String prefix(String address) =>
        address.substring(0, address.lastIndexOf('.'));
    final own = await ref.read(localNetworkProvider).addresses();
    return own
        .map(prefix)
        .toSet()
        .intersection(addresses.map(prefix).toSet())
        .isNotEmpty;
  }

  Future<Device?> pairWithDevice(Device device) => _run((local) {
    final reachable = ref
        .read(discoveryControllerProvider.notifier)
        .routes(device.id)
        .firstOrNull;
    if (reachable == null) {
      throw const PairingException(PairingFailure.unreachable);
    }
    return ref
        .read(pairingClientProvider)
        .pairWithCode(
          local,
          address: reachable.address,
          port: reachable.port,
          expected: reachable.fingerprint,
          onCode: _show,
        );
  });

  Future<Device?> pairWithAddress(String address, int port) => _run(
    (local) => ref
        .read(pairingClientProvider)
        .pairWithCode(local, address: address, port: port, onCode: _show),
  );

  /// Appareil relié, ou nul si la tentative échoue ou est abandonnée.
  Future<Device?> _run(
    Future<PairedDevice> Function(LocalDevice) action, {
    String? group,
  }) async {
    if (state is PairingConnecting || state is PairingCode) return null;
    final attempt = ++_attempt;
    state = const PairingConnecting();
    try {
      final local = await ref.read(localDeviceProvider.future);
      final paired = await action(local);
      final PairingSucceeded result;
      if (group == null) {
        ref.read(discoveryControllerProvider.notifier).remember(paired);
        result = _paired(paired);
      } else {
        // Être du même groupe suffit : rien de plus à retenir.
        result = PairingSucceeded(
          paired.device,
          trusted: true,
          group: ref.read(groupsControllerProvider.notifier).find(group),
        );
      }
      if (attempt != _attempt) return null;
      _finish(result);
      return paired.device;
    } on _WifiNeeded catch (needed) {
      if (attempt == _attempt) _finish(needed.state);
    } on PairingException catch (error) {
      if (attempt == _attempt) _finish(PairingFailed(error.failure));
    } on Object {
      if (attempt == _attempt) {
        _finish(const PairingFailed(PairingFailure.interrupted));
      }
    }
    return null;
  }

  void showIncoming(PendingCode pending) {
    // Une association est déjà à l'écran : refuser la nouvelle demande.
    final again = pending.retry && state is PairingCode;
    if (!again && (state is PairingConnecting || state is PairingCode)) {
      pending.cancel();
      return;
    }
    _attempt++;
    _show(pending);
  }

  void incomingPaired(PairedDevice paired) {
    final result = _paired(paired);
    if (state is! PairingConnecting) _finish(result);
  }

  PairingSucceeded _paired(PairedDevice paired) {
    ref.read(pairedDevicesProvider.notifier).add(paired);
    final trust = ref.read(trustedPeersProvider.notifier);
    final trusted = trust.contains(paired.device.id);
    // Nom ou adresse peuvent avoir changé depuis.
    if (trusted) unawaited(trust.trust(paired));
    return PairingSucceeded(paired.device, trusted: trusted);
  }

  /// Conserve l'association après la fermeture de KATCHI, puis ferme.
  Future<void> trust() async {
    final current = state;
    if (current is! PairingSucceeded) return;
    final paired = ref.read(pairedDevicesProvider)[current.peer.id];
    if (paired != null) {
      await ref.read(trustedPeersProvider.notifier).trust(paired);
    }
    close();
  }

  /// Se termine quand la personne a fermé la fenêtre d'association.
  Future<void> get closed async {
    if (state is PairingIdle) return;
    await (_closed ??= Completer<void>()).future;
  }

  void incomingFailed(PairingFailure failure) {
    if (state is PairingCode) _finish(PairingFailed(failure));
  }

  /// Retenir ou non cet appareil, une fois le code vérifié.
  void remember({required bool value}) => _remember = value;

  void enterCode(String code) {
    final current = state;
    if (current is! PairingCode || current.code != null) return;
    state = PairingCode(peer: current.peer, checking: true);
    _pending?.enter(code);
  }

  /// Ferme la fenêtre. Un code en attente vaut alors refus.
  void close() {
    _pending?.cancel();
    _attempt++;
    _finish(const PairingIdle());
    _closed?.complete();
    _closed = null;
  }

  void _show(PendingCode pending) {
    if (!pending.retry) _remember = null;
    _pending = pending;
    state = PairingCode(
      peer: pending.peer,
      code: pending.code,
      retry: pending.retry,
    );
  }

  void _finish(PairingState next) {
    if (!ref.mounted) return;
    _pending = null;
    final remember = _remember;
    _remember = null;
    if (next case PairingSucceeded(:final peer, trusted: false)
        when remember != null) {
      if (!remember) return close();
      state = PairingSucceeded(peer, trusted: true);
      unawaited(trust());
      return;
    }
    state = next;
  }
}

final pairingControllerProvider =
    NotifierProvider<PairingController, PairingState>(PairingController.new);

final pairingStateProvider = Provider<PairingState>(
  (ref) => ref.watch(pairingControllerProvider),
);

/// La lecture par caméra n'existe que sur téléphone et tablette.
final canScanQrProvider = Provider<bool>(
  (ref) => ref.watch(devicePlatformProvider).isMobile,
);
