import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../network/local_wifi.dart';
import 'receive_state.dart';

sealed class HotspotState {
  const HotspotState();
}

class HotspotOff extends HotspotState {
  const HotspotOff();
}

class HotspotStarting extends HotspotState {
  const HotspotStarting();
}

/// Point d'accès réellement créé par le système.
class HotspotOn extends HotspotState {
  const HotspotOn({required this.access, required this.addresses});

  final WifiAccess access;

  /// Adresses de cet appareil apparues avec ce réseau.
  final List<String> addresses;
}

class HotspotFailed extends HotspotState {
  const HotspotFailed(this.failure);

  final WifiFailure failure;
}

class HotspotController extends Notifier<HotspotState> {
  /// Temps laissé au système pour donner une adresse au nouveau réseau.
  static const _attempts = 50;
  static const _step = Duration(milliseconds: 400);

  /// Change à chaque création ou arrêt : une création abandonnée est défaite.
  int _attempt = 0;
  Future<void> _last = Future.value();

  @override
  HotspotState build() {
    final wifi = ref.watch(localWifiProvider);
    final stopped = wifi.hostingStopped.listen((_) => _ended());
    ref.onDispose(() {
      unawaited(stopped.cancel());
      unawaited(wifi.stopHosting().then((_) {}, onError: (_) {}));
    });
    return const HotspotOff();
  }

  Future<void> start() {
    if (state is HotspotStarting || state is HotspotOn) return _last;
    state = const HotspotStarting();
    final attempt = ++_attempt;
    // Android refuse deux créations à la fois : laisser finir la précédente.
    return _last = _last.then((_) => _create(attempt));
  }

  Future<void> _create(int attempt) async {
    bool abandoned() => !ref.mounted || attempt != _attempt;
    if (abandoned()) return;
    final network = ref.read(localNetworkProvider);
    try {
      final before = {...await network.addresses()};
      final wifi = ref.read(localWifiProvider);
      final access = await wifi.host();
      var added = const <String>[];
      for (var i = 0; i < _attempts && added.isEmpty && !abandoned(); i++) {
        added = [
          for (final address in await network.addresses())
            if (!before.contains(address)) address,
        ];
        if (added.isEmpty) await Future<void>.delayed(_step);
      }
      if (abandoned()) return await wifi.stopHosting();
      if (added.isEmpty) {
        // Allumé, mais personne ne pourrait y joindre KATCHI.
        await wifi.stopHosting();
        throw const WifiException(WifiFailure.failed);
      }
      state = HotspotOn(access: access, addresses: added);
      // Le QR Code doit maintenant contenir l'accès à ce réseau.
      await ref.read(receiveControllerProvider.notifier).start();
    } on WifiException catch (error) {
      if (!abandoned()) state = HotspotFailed(error.failure);
    } on Object {
      if (!abandoned()) state = const HotspotFailed(WifiFailure.failed);
    }
  }

  Future<void> stop() async {
    if (state is HotspotStarting) {
      _attempt++;
      state = const HotspotOff();
      return;
    }
    if (state is! HotspotOn) return;
    try {
      await ref.read(localWifiProvider).stopHosting();
    } on WifiException {
      // Déjà arrêté par le système.
    }
    await _ended();
  }

  Future<void> _ended() async {
    if (!ref.mounted || state is! HotspotOn) return;
    state = const HotspotOff();
    final receive = ref.read(receiveControllerProvider.notifier);
    if (receive.isRunning) await receive.start();
  }
}

final hotspotControllerProvider =
    NotifierProvider<HotspotController, HotspotState>(HotspotController.new);

final hotspotStateProvider = Provider<HotspotState>(
  (ref) => ref.watch(hotspotControllerProvider),
);

/// Vrai si ce téléphone peut créer lui-même un point d'accès.
final canHostWifiProvider = FutureProvider<bool>(
  (ref) => ref.watch(localWifiProvider).canHost(),
);

class HotspotActions {
  const HotspotActions({required this.start, required this.stop});

  final VoidCallback start;
  final VoidCallback stop;
}

/// Nul si le système ne le permet pas à KATCHI.
final hotspotActionsProvider = Provider<HotspotActions?>((ref) {
  if (ref.watch(canHostWifiProvider).value != true) return null;
  final controller = ref.watch(hotspotControllerProvider.notifier);
  return HotspotActions(start: controller.start, stop: controller.stop);
});
