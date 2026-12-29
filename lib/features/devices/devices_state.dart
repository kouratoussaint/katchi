import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/discovery/service_discovery.dart';
import '../../network/pairing/pairing_client.dart';
import '../../network/pairing/pairing_models.dart';
import '../settings/bluetooth_state.dart';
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
  const DiscoveryResults({
    required this.devices,
    required this.searching,
    this.nearby = const [],
  });

  final List<Device> devices;

  /// Vus par Bluetooth, mais pas joignables : sans doute un autre réseau.
  final List<NearbyPeer> nearby;
  final bool searching;
}

/// Appareil proche dont rien ne prouve qu'il soit joignable. Son nom n'est pas
/// vérifié.
class NearbyPeer {
  const NearbyPeer({required this.name, required this.platform});

  final String name;
  final DevicePlatform platform;
}

class DeviceActions {
  const DeviceActions({
    required this.search,
    required this.requestPermission,
    this.lookAround,
  });

  final VoidCallback search;

  /// Cherche sans que la personne l'ait demandé, si cela ne la dérange pas.
  final VoidCallback? lookAround;
  final VoidCallback requestPermission;
}

/// Cherche les appareils et vérifie régulièrement qu'ils répondent.
class DiscoveryController extends Notifier<DiscoveryState> {
  static const _recheckEvery = Duration(seconds: 10);
  static const _searchLooksEmptyAfter = Duration(seconds: 8);

  StreamSubscription<DiscoveryEvent>? _subscription;
  StreamSubscription<DiscoveryEvent>? _bluetooth;
  Timer? _recheck;
  Timer? _patience;
  final _services = <String, ServiceRecord>{};
  final _reachable = <String, ReachableDevice>{};
  final _probing = <String>{};
  final _unreachable = <String>{};

  /// Appareils associés joints par QR Code ou adresse : ils restent proposés
  /// même si le réseau bloque la recherche, tant qu'ils répondent.
  final _known = <String, ServiceRecord>{};

  bool _waitingForPermission = false;
  bool _exploring = false;

  /// Change à chaque démarrage ou arrêt : une réponse tardive est ignorée.
  int _generation = 0;

  @override
  DiscoveryState build() {
    ref.onDispose(_release);
    return const DiscoveryIdle();
  }

  bool get isRunning => _subscription != null;

  /// Vrai aussi pendant l'attente d'un réseau.
  bool get isActive => _recheck != null;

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

  void forget(Device device) {
    final key = 'associé ${device.id}';
    _known.remove(key);
    _services.remove(key);
    if (_reachable.remove(key) != null) _publish();
  }

  static const _searched = 'recherche';

  /// Chez Apple, la première recherche fait poser une question par le système :
  /// elle attend que la personne touche « Chercher ».
  Future<void> lookAround() async {
    if (state is! DiscoveryIdle) return;
    if (_asksFirst) {
      final store = await ref.read(localStoreProvider.future);
      if (!ref.mounted || store.setting(_searched) != 'oui') return;
    }
    if (state is DiscoveryIdle) await start();
  }

  bool get _asksFirst => switch (ref.read(devicePlatformProvider)) {
    DevicePlatform.ios || DevicePlatform.macos => true,
    _ => false,
  };

  Future<void> _rememberSearch() async {
    try {
      final store = await ref.read(localStoreProvider.future);
      if (ref.mounted) store.saveSetting(_searched, 'oui');
    } on Object {
      // La question sera seulement reposée par un appui.
    }
  }

  Future<void> start() async {
    _release();
    final generation = _generation;
    state = const DiscoveryResults(devices: [], searching: true);
    if ((await _addresses()).isEmpty) {
      if (generation == _generation) _waitForNetwork();
      return;
    }
    if (_asksFirst) unawaited(_rememberSearch());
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
    unawaited(_browseByBluetooth());
    _services.addAll(_known);
    for (final record in _known.values) {
      unawaited(_probe(record));
    }
    _patience = Timer(_searchLooksEmptyAfter, () {
      _patience = null;
      _publish();
    });
    unawaited(_exploreGroup());
    _recheck = Timer.periodic(_recheckEvery, (_) => _recheckAll());
  }

  /// La recherche repart seule dès qu'un réseau apparaît.
  void _waitForNetwork() {
    state = const DiscoveryNoNetwork();
    _recheck = Timer.periodic(const Duration(seconds: 5), (_) async {
      final generation = _generation;
      final found = (await _addresses()).isNotEmpty;
      if (found && generation == _generation) await start();
    });
  }

  Future<void> _browseByBluetooth() async {
    final generation = _generation;
    if (!await ref.read(bluetoothControllerProvider.notifier).isUsable()) {
      return;
    }
    if (generation != _generation) return;
    // Un échec ici ne doit pas cacher ce que le réseau a trouvé.
    _bluetooth = ref
        .read(bluetoothDiscoveryProvider)
        .browse()
        .listen(_handle, onError: (_) {});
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
    unawaited(_bluetooth?.cancel());
    _bluetooth = null;
    _recheck?.cancel();
    _recheck = null;
    _patience?.cancel();
    _patience = null;
    _waitingForPermission = false;
    _services.clear();
    _reachable.clear();
    _probing.clear();
    _unreachable.clear();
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
        final wasShown = _unreachable.remove(name);
        if (_reachable.remove(name) != null || wasShown) _publish();
    }
  }

  Future<void> _recheckAll() async {
    final generation = _generation;
    final empty = (await _addresses()).isEmpty;
    if (generation != _generation) return;
    if (empty) {
      _release();
      _waitForNetwork();
      return;
    }
    for (final record in [..._services.values]) {
      unawaited(_probe(record));
    }
    unawaited(_exploreGroup());
  }

  /// Sur un Wi-Fi KATCHI, essaie directement les adresses possibles : le
  /// téléphone qui l'a créé, ou ceux qui l'ont rejoint.
  Future<void> _exploreGroup() async {
    if (_exploring) return;
    final group = ref.read(groupNetworkProvider);
    if (_reachable.values.any((r) => group.contains(r.address))) return;
    _exploring = true;
    final generation = _generation;
    try {
      final own = (await _addresses()).where(group.contains).firstOrNull;
      if (own == null) return;
      final hosts = own == group.gateway
          ? await group.neighbours()
          : [group.gateway];
      if (generation != _generation || !isRunning) return;
      for (final host in hosts) {
        final record = ServiceRecord(
          name: 'wifi $host',
          port: group.port,
          platform: DevicePlatform.android,
          addresses: [host],
        );
        _services[record.name] = record;
        unawaited(_probe(record));
      }
    } finally {
      _exploring = false;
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
      final isNew = found == null && _unreachable.add(record.name);
      if (_reachable.remove(record.name) != null || isNew) _publish();
    } else {
      _unreachable.remove(record.name);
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
    final nearby = <(String, DevicePlatform), NearbyPeer>{};
    for (final name in _unreachable) {
      final record = _services[name];
      final label = record?.label;
      if (record == null || label == null) continue;
      final platform = record.platform;
      if (devices.any((d) => d.name == label && d.platform == platform)) {
        continue;
      }
      nearby[(label, platform)] = NearbyPeer(name: label, platform: platform);
    }
    state = DiscoveryResults(
      devices: devices,
      searching: _patience != null,
      nearby: nearby.values.toList(),
    );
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
    lookAround: controller.lookAround,
  );
});
