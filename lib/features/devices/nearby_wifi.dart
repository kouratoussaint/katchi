import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/katchi_wifi.dart';
import '../../network/local_wifi.dart';
import '../receive/receive_state.dart';
import '../transfers/transfers_state.dart';
import 'devices_state.dart';
import 'trusted_state.dart';

/// Wi-Fi créés par des téléphones et visibles d'ici.
class NearbyWifiState {
  const NearbyWifiState({
    this.sight = WifiSight.unsupported,
    this.networks = const [],
    this.joining,
    this.failed,
  });

  final WifiSight sight;
  final List<KatchiWifi> networks;

  /// Connexion en route.
  final KatchiWifi? joining;

  /// Dernier essai manqué, avec sa raison.
  final (KatchiWifi, WifiFailure)? failed;

  /// Vrai si un Wi-Fi à rejoindre se montre : inutile de se plaindre de ne pas
  /// en avoir.
  bool get found => networks.isNotEmpty || joining != null;

  NearbyWifiState _with({
    WifiSight? sight,
    List<KatchiWifi>? networks,
    KatchiWifi? joining,
    (KatchiWifi, WifiFailure)? failed,
  }) => NearbyWifiState(
    sight: sight ?? this.sight,
    networks: networks ?? this.networks,
    joining: joining,
    failed: failed,
  );
}

/// Sur ordinateur, regarde les Wi-Fi proches tant que KATCHI cherche ou attend
/// quelqu'un. Un téléphone scanne plutôt le code de l'autre.
class NearbyWifiController extends Notifier<NearbyWifiState> {
  static const _every = Duration(seconds: 12);

  /// Temps laissé au Wi-Fi rejoint pour donner une adresse.
  static const _patience = Duration(seconds: 30);
  static const _step = Duration(milliseconds: 500);
  static const _asked = 'wifi_proches';

  Timer? _timer;
  bool _looking = false;

  /// Une recherche oublie parfois un réseau : il reste affiché une fois de
  /// plus avant de disparaître.
  List<KatchiWifi> _before = const [];

  @override
  NearbyWifiState build() {
    ref.onDispose(() => _timer?.cancel());
    if (ref.watch(devicePlatformProvider).isMobile) {
      return const NearbyWifiState();
    }
    final searching = ref.watch(
      discoveryControllerProvider.select((state) => state is! DiscoveryIdle),
    );
    final receiving = ref.watch(
      receiveControllerProvider.select((state) => state is! ReceiveInactive),
    );
    _timer?.cancel();
    _before = const [];
    if (searching || receiving) {
      _timer = Timer.periodic(_every, (_) => look());
      unawaited(Future.microtask(look));
    }
    return const NearbyWifiState();
  }

  LocalWifi get _wifi => ref.read(localWifiProvider);

  Future<bool> _onGroup() async {
    try {
      return (await ref.read(localNetworkProvider).addresses()).any(
        ref.read(groupNetworkProvider).contains,
      );
    } on Object {
      return false;
    }
  }

  Future<void> look() async {
    if (_looking || state.joining != null) return;
    // Fenêtre fermée ou cachée : personne pour toucher « Se connecter ».
    if (!ref.read(windowShownProvider)()) return;
    // Chercher ralentirait un partage en cours.
    if (ref.read(transferControllerProvider.notifier).isBusy) return;
    _looking = true;
    try {
      if (await _onGroup()) {
        if (ref.mounted) state = state._with(networks: const []);
        return;
      }
      final sight = await _sight();
      if (!ref.mounted) return;
      if (sight != WifiSight.ready) {
        state = NearbyWifiState(sight: sight);
        return;
      }
      final names = await _wifi.scan();
      if (!ref.mounted || state.joining != null) return;
      final found = names.map(KatchiWifi.parse).nonNulls.toSet().toList();
      final shown = {...found, ..._before}.toList()
        ..sort((a, b) => a.ssid.compareTo(b.ssid));
      _before = found;
      state = state._with(sight: sight, networks: shown, failed: state.failed);
    } on WifiException catch (error) {
      if (!ref.mounted) return;
      if (error.failure == WifiFailure.permission) {
        state = const NearbyWifiState(sight: WifiSight.denied);
      }
    } on Object {
      // La prochaine recherche s'en chargera.
    } finally {
      _looking = false;
    }
  }

  /// Windows ne dit pas s'il posera la question : elle ne se répète pas.
  Future<WifiSight> _sight() async {
    final sight = await _wifi.sight();
    if (sight != WifiSight.ask ||
        ref.read(devicePlatformProvider) != DevicePlatform.windows) {
      return sight;
    }
    final store = await ref.read(localStoreProvider.future);
    return store.setting(_asked) == 'oui' ? WifiSight.ready : sight;
  }

  /// La personne accepte que le système pose sa question.
  Future<void> allow() async {
    final sight = await _wifi.askSight();
    if (!ref.mounted) return;
    if (sight == WifiSight.ready) {
      final store = await ref.read(localStoreProvider.future);
      store.saveSetting(_asked, 'oui');
      if (!ref.mounted) return;
    }
    state = NearbyWifiState(sight: sight);
    await look();
  }

  /// Rejoint [network], puis laisse la recherche trouver le téléphone.
  Future<void> join(KatchiWifi network) async {
    if (state.joining != null) return;
    state = state._with(joining: network);
    try {
      await _wifi.join(network.access);
      final watch = Stopwatch()..start();
      while (!await _onGroup()) {
        if (watch.elapsed > _patience) {
          throw const WifiException(WifiFailure.refused);
        }
        await Future<void>.delayed(_step);
        if (!ref.mounted) return;
      }
      if (!ref.mounted) return;
      _before = const [];
      final receive = ref.read(receiveControllerProvider.notifier);
      if (receive.isActive) await receive.start();
      await ref.read(discoveryControllerProvider.notifier).start();
      if (ref.mounted) state = state._with(networks: const []);
    } on WifiException catch (error) {
      if (ref.mounted) state = state._with(failed: (network, error.failure));
    } on Object {
      if (ref.mounted) {
        state = state._with(failed: (network, WifiFailure.refused));
      }
    }
  }
}

final nearbyWifiControllerProvider =
    NotifierProvider<NearbyWifiController, NearbyWifiState>(
      NearbyWifiController.new,
    );

final nearbyWifiProvider = Provider<NearbyWifiState>(
  (ref) => ref.watch(nearbyWifiControllerProvider),
);

class NearbyWifiActions {
  const NearbyWifiActions({
    required this.look,
    required this.allow,
    required this.join,
  });

  final VoidCallback look;
  final VoidCallback allow;
  final ValueChanged<KatchiWifi> join;
}

final nearbyWifiActionsProvider = Provider<NearbyWifiActions>((ref) {
  final controller = ref.watch(nearbyWifiControllerProvider.notifier);
  return NearbyWifiActions(
    look: controller.look,
    allow: controller.allow,
    join: controller.join,
  );
});

/// Nom de la personne : celui d'un appareil retenu, sinon celui écrit dans le
/// nom du Wi-Fi.
final wifiOwnerProvider = Provider.family<String?, KatchiWifi>((ref, network) {
  for (final trusted in ref.watch(trustedDevicesProvider)) {
    if (KatchiWifi.codeOfId(trusted.device.id) == network.code) {
      return trusted.device.name;
    }
  }
  return network.owner;
});
