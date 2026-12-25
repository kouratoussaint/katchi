import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_models.dart';
import '../devices/devices_state.dart';
import '../devices/local_device.dart';

sealed class PairingState {
  const PairingState();
}

class PairingIdle extends PairingState {
  const PairingIdle();
}

class PairingConnecting extends PairingState {
  const PairingConnecting();
}

/// Les deux personnes comparent le code.
class PairingComparing extends PairingState {
  const PairingComparing({
    required this.code,
    required this.peer,
    this.confirmed = false,
  });

  final String code;
  final Device peer;

  /// Vrai si l'utilisateur a confirmé et que l'autre appareil doit répondre.
  final bool confirmed;
}

class PairingSucceeded extends PairingState {
  const PairingSucceeded(this.peer);

  final Device peer;
}

class PairingFailed extends PairingState {
  const PairingFailed(this.failure);

  final PairingFailure failure;
}

/// Appareils associés, oubliés à la fermeture de l'application.
class PairedDevicesController extends Notifier<Map<String, PairedDevice>> {
  @override
  Map<String, PairedDevice> build() => const {};

  void add(PairedDevice paired) => state = {...state, paired.device.id: paired};

  void remove(Device device) => state = {...state}..remove(device.id);
}

final pairedDevicesProvider =
    NotifierProvider<PairedDevicesController, Map<String, PairedDevice>>(
      PairedDevicesController.new,
    );

/// Identifiants des appareils associés.
final pairedIdsProvider = Provider<Set<String>>(
  (ref) => ref.watch(pairedDevicesProvider).keys.toSet(),
);

/// Déroulé d'une association, qu'elle vienne d'ici ou de l'autre appareil.
class PairingController extends Notifier<PairingState> {
  PendingComparison? _pending;

  /// Identifie la tentative en cours : le résultat d'une tentative quittée par
  /// l'utilisateur ne doit plus rien afficher.
  int _attempt = 0;

  @override
  PairingState build() => const PairingIdle();

  Future<void> pairWithQr(String text) => _run((local) {
    final payload = QrPayload.parse(text);
    return ref.read(pairingClientProvider).pairWithQr(local, payload);
  });

  Future<void> pairWithDevice(Device device) => _run((local) {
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
          onComparison: _show,
        );
  });

  Future<void> pairWithAddress(String address, int port) => _run(
    (local) => ref
        .read(pairingClientProvider)
        .pairWithCode(local, address: address, port: port, onComparison: _show),
  );

  Future<void> _run(Future<PairedDevice> Function(LocalDevice) action) async {
    if (state is PairingConnecting || state is PairingComparing) return;
    final attempt = ++_attempt;
    state = const PairingConnecting();
    try {
      final local = await ref.read(localDeviceProvider.future);
      final paired = await action(local);
      ref.read(pairedDevicesProvider.notifier).add(paired);
      ref.read(discoveryControllerProvider.notifier).remember(paired);
      if (attempt == _attempt) _finish(PairingSucceeded(paired.device));
    } on PairingException catch (error) {
      if (attempt == _attempt) _finish(PairingFailed(error.failure));
    } on Object {
      if (attempt == _attempt) {
        _finish(const PairingFailed(PairingFailure.interrupted));
      }
    }
  }

  void showIncoming(PendingComparison pending) {
    // Une association est déjà à l'écran : refuser la nouvelle demande.
    if (state is PairingConnecting || state is PairingComparing) {
      pending.decide(identical: false);
      return;
    }
    _attempt++;
    _show(pending);
  }

  void incomingPaired(PairedDevice paired) {
    ref.read(pairedDevicesProvider.notifier).add(paired);
    if (state is! PairingConnecting) _finish(PairingSucceeded(paired.device));
  }

  void incomingFailed(PairingFailure failure) {
    if (state is PairingComparing) _finish(PairingFailed(failure));
  }

  void decide({required bool identical}) {
    final current = state;
    if (current is! PairingComparing) return;
    if (identical) {
      state = PairingComparing(
        code: current.code,
        peer: current.peer,
        confirmed: true,
      );
    }
    _pending?.decide(identical: identical);
  }

  /// Ferme la fenêtre. Une comparaison en attente vaut alors refus.
  void close() {
    _pending?.decide(identical: false);
    _attempt++;
    _finish(const PairingIdle());
  }

  void _show(PendingComparison pending) {
    _pending = pending;
    state = PairingComparing(code: pending.code, peer: pending.peer);
  }

  void _finish(PairingState next) {
    if (!ref.mounted) return;
    _pending = null;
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
