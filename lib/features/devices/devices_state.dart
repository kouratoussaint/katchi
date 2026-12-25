import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/discovery/service_discovery.dart';
import '../../network/pairing/pairing_client.dart';
import '../../network/pairing/pairing_models.dart';
import 'local_device.dart';

sealed class DiscoveryState {
  const DiscoveryState();
}

/// Aucune recherche en cours : elle commence à la demande de l'utilisateur.
class DiscoveryIdle extends DiscoveryState {
  const DiscoveryIdle();
}

class DiscoveryPermissionNeeded extends DiscoveryState {
  const DiscoveryPermissionNeeded();
}

class DiscoveryNoNetwork extends DiscoveryState {
  const DiscoveryNoNetwork();
}

class DiscoveryFailed extends DiscoveryState {
  const DiscoveryFailed();
}

/// Appareils joignables, avec preuve de connectivité pour chacun.
class DiscoveryResults extends DiscoveryState {
  const DiscoveryResults({required this.devices, required this.searching});

  final List<Device> devices;
  final bool searching;
}

class DeviceActions {
  const DeviceActions({
    required this.search,
    required this.requestPermission,
    this.forget,
  });

  final VoidCallback search;
  final VoidCallback requestPermission;

  /// Nul tant que les appareils de confiance ne sont pas livrés (Lot 05).
  final ValueChanged<TrustedDevice>? forget;
}

/// Cherche les appareils et vérifie régulièrement qu'ils répondent.
class DiscoveryController extends Notifier<DiscoveryState> {
  static const _recheckEvery = Duration(seconds: 10);
  static const _searchLooksEmptyAfter = Duration(seconds: 8);

  StreamSubscription<DiscoveryEvent>? _subscription;
  Timer? _recheck;
  Timer? _patience;
  final _services = <String, ServiceRecord>{};
  final _reachable = <String, ReachableDevice>{};
  final _probing = <String>{};

  /// Appareils associés joints par QR Code ou adresse : ils restent proposés
  /// même si le réseau bloque la recherche, tant qu'ils répondent.
  final _known = <String, ServiceRecord>{};

  bool _waitingForPermission = false;

  /// Change à chaque démarrage ou arrêt : une réponse tardive est ignorée.
  int _generation = 0;

  @override
  DiscoveryState build() {
    ref.onDispose(_release);
    return const DiscoveryIdle();
  }

  bool get isRunning => _subscription != null;

  void remember(PairedDevice paired) {
    final route = paired.route;
    if (route == null) return;
    final key = 'associé ${paired.device.id}';
    final record = _known[key] = ServiceRecord(
      name: key,
      port: route.$2,
      platform: paired.device.platform,
      addresses: [route.$1],
    );
    if (!isRunning) return;
    _services[key] = record;
    unawaited(_probe(record));
  }

  Future<void> start() async {
    _release();
    final generation = _generation;
    state = const DiscoveryResults(devices: [], searching: true);
    if ((await _addresses()).isEmpty) {
      if (generation == _generation) state = const DiscoveryNoNetwork();
      return;
    }
    if (generation != _generation) return;
    _subscription = ref
        .read(serviceDiscoveryProvider)
        .browse()
        .listen(
          _handle,
          onError: (Object error) {
            _release();
            state = error is LocalNetworkDenied
                ? const DiscoveryPermissionNeeded()
                : const DiscoveryFailed();
          },
        );
    _services.addAll(_known);
    for (final record in _known.values) {
      unawaited(_probe(record));
    }
    _patience = Timer(_searchLooksEmptyAfter, () {
      _patience = null;
      _publish();
    });
    _recheck = Timer.periodic(_recheckEvery, (_) => _recheckAll());
  }

  void stop() {
    _release();
    state = const DiscoveryIdle();
  }

  /// Toutes les adresses où cet appareil a répondu, la plus récente d'abord.
  List<ReachableDevice> routes(String deviceId) =>
      [..._reachable.values.where((r) => r.device.id == deviceId)].reversed
          .toList();

  void _release() {
    _generation++;
    unawaited(_subscription?.cancel());
    _subscription = null;
    _recheck?.cancel();
    _patience?.cancel();
    _patience = null;
    _waitingForPermission = false;
    _services.clear();
    _reachable.clear();
    _probing.clear();
  }

  Future<List<String>> _addresses() async {
    try {
      return await ref.read(localNetworkProvider).addresses();
    } on Object {
      return const [];
    }
  }

  void _handle(DiscoveryEvent event) {
    switch (event) {
      case LocalNetworkPending():
        _waitingForPermission = true;
        state = const DiscoveryPermissionNeeded();
      case DiscoveryStarted():
        _waitingForPermission = false;
        _publish();
      case ServiceFound(:final record):
        _services[record.name] = record;
        unawaited(_probe(record));
      case ServiceLost(:final name):
        _services.remove(name);
        if (_reachable.remove(name) != null) _publish();
    }
  }

  Future<void> _recheckAll() async {
    final generation = _generation;
    final empty = (await _addresses()).isEmpty;
    if (generation != _generation) return;
    if (empty) {
      _release();
      state = const DiscoveryNoNetwork();
      return;
    }
    for (final record in [..._services.values]) {
      unawaited(_probe(record));
    }
  }

  Future<void> _probe(ServiceRecord record) async {
    if (!_probing.add(record.name)) return;
    final generation = _generation;
    final client = ref.read(pairingClientProvider);
    ReachableDevice? found;
    for (final address in record.addresses) {
      try {
        found = await client.probe(address, record.port);
        break;
      } on PairingException {
        continue;
      }
    }
    if (generation != _generation) return;
    _probing.remove(record.name);
    if (!_services.containsKey(record.name)) return;
    final own = await ref.read(localDeviceProvider.future);
    if (generation != _generation) return;
    if (found == null ||
        listEquals(found.fingerprint, own.identity.fingerprint)) {
      if (_reachable.remove(record.name) != null) _publish();
    } else {
      _reachable
        ..remove(record.name)
        ..[record.name] = found;
      _publish();
    }
  }

  void _publish() {
    if (!isRunning || _waitingForPermission) return;
    final devices = {
      for (final reachable in _reachable.values)
        reachable.device.id: reachable.device,
    }.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    state = DiscoveryResults(devices: devices, searching: _patience != null);
  }
}

final discoveryControllerProvider =
    NotifierProvider<DiscoveryController, DiscoveryState>(
      DiscoveryController.new,
    );

final discoveryProvider = Provider<DiscoveryState>(
  (ref) => ref.watch(discoveryControllerProvider),
);

final deviceActionsProvider = Provider<DeviceActions?>((ref) {
  final controller = ref.watch(discoveryControllerProvider.notifier);
  return DeviceActions(
    search: controller.start,
    // Le système pose la question lors du premier accès au réseau.
    requestPermission: controller.start,
  );
});

final trustedDevicesProvider = Provider<List<TrustedDevice>>((ref) => const []);
