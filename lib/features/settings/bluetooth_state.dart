import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../network/discovery/bluetooth_discovery.dart';
import '../devices/devices_state.dart';
import '../receive/receive_state.dart';

class BluetoothState {
  const BluetoothState({this.enabled = false, this.problem});

  final bool enabled;

  /// Raison pour laquelle le Bluetooth ne sert pas, s'il y en a une.
  final BluetoothStatus? problem;
}

/// Découverte par Bluetooth, éteinte tant que la personne ne l'a pas choisie.
class BluetoothController extends Notifier<BluetoothState> {
  static const _setting = 'bluetooth';

  @override
  BluetoothState build() => BluetoothState(
    enabled: ref.watch(localStoreProvider).value?.setting(_setting) == 'oui',
  );

  Future<void> setEnabled(bool enabled) async {
    BluetoothStatus? problem;
    if (enabled) {
      final status = await _authorize();
      if (status != BluetoothStatus.ready) problem = status;
    }
    // Éteint mais autorisé : il servira dès que la personne le rallumera.
    final kept = enabled && (problem == null || problem == BluetoothStatus.off);
    final store = await ref.read(localStoreProvider.future);
    store.saveSetting(_setting, kept ? 'oui' : 'non');
    if (!ref.mounted) return;
    state = BluetoothState(enabled: kept, problem: problem);
    final receive = ref.read(receiveControllerProvider.notifier);
    if (receive.isRunning) await receive.start();
    final discovery = ref.read(discoveryControllerProvider.notifier);
    if (discovery.isRunning) await discovery.start();
  }

  /// À appeler juste avant de s'en servir.
  Future<bool> isUsable() async {
    if (!state.enabled) return false;
    final status = await _authorize();
    final ready = status == BluetoothStatus.ready;
    if (ref.mounted && state.enabled) {
      state = BluetoothState(enabled: true, problem: ready ? null : status);
    }
    return ready;
  }

  Future<BluetoothStatus> _authorize() async {
    try {
      return await ref.read(bluetoothDiscoveryProvider).authorize();
    } on Object {
      return BluetoothStatus.unsupported;
    }
  }
}

final bluetoothControllerProvider =
    NotifierProvider<BluetoothController, BluetoothState>(
      BluetoothController.new,
    );

final bluetoothStateProvider = Provider<BluetoothState>(
  (ref) => ref.watch(bluetoothControllerProvider),
);

final setBluetoothProvider = Provider<ValueChanged<bool>>(
  (ref) => ref.watch(bluetoothControllerProvider.notifier).setEnabled,
);
