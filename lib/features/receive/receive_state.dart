import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../network/discovery/service_discovery.dart';
import '../../network/local_wifi.dart';
import '../../network/pairing/pairing_server.dart';
import '../devices/local_device.dart';
import '../groups/groups_state.dart';
import '../pairing/pairing_state.dart';
import '../settings/bluetooth_state.dart';
import '../transfers/transfers_state.dart';
import 'hotspot_state.dart';

sealed class ReceiveState {
  const ReceiveState();
}

class ReceiveInactive extends ReceiveState {
  const ReceiveInactive();
}

class ReceiveStarting extends ReceiveState {
  const ReceiveStarting();
}

class ReceiveNoNetwork extends ReceiveState {
  const ReceiveNoNetwork();
}

class ReceiveFailed extends ReceiveState {
  const ReceiveFailed();
}

/// Présence de cet appareil dans les recherches des autres. Le QR Code et
/// l'adresse fonctionnent dans tous les cas.
enum Announcement {
  /// Le système n'a pas encore répondu, par exemple s'il pose une question.
  pending,
  active,
  denied,
  unavailable,
}

/// L'appareil répond réellement aux connexions du réseau local.
class ReceiveReady extends ReceiveState {
  const ReceiveReady({
    required this.deviceName,
    required this.qrData,
    required this.qrExpiresAt,
    required this.addresses,
    required this.port,
    required this.announcement,
    this.wifi,
  });

  final String deviceName;
  final String qrData;
  final DateTime qrExpiresAt;
  final List<String> addresses;
  final int port;

  final Announcement announcement;

  /// Point d'accès créé ici, contenu dans le QR Code.
  final WifiAccess? wifi;
}

class ReceiveActions {
  const ReceiveActions({
    required this.start,
    required this.stop,
    required this.renewQr,
    this.accept,
    this.refuse,
  });

  final VoidCallback start;
  final VoidCallback stop;
  final VoidCallback renewQr;

  final ValueChanged<IncomingRequest>? accept;
  final ValueChanged<IncomingRequest>? refuse;
}

/// Rend cet appareil visible et répond aux demandes d'association.
class ReceiveController extends Notifier<ReceiveState> {
  PairingServer? _server;
  ServiceHandle? _stopAdvertising;
  ServiceHandle? _stopBluetooth;
  Timer? _watch;
  int _generation = 0;

  @override
  ReceiveState build() {
    ref.onDispose(() => unawaited(_release()));
    return const ReceiveInactive();
  }

  bool get isRunning => _server != null;

  /// Vrai aussi pendant l'attente d'un réseau.
  bool get isActive => _watch != null;

  /// À la demande de la personne. Sans aucun réseau, un téléphone Android en
  /// crée un. Les redémarrages automatiques ne le font pas : le Wi-Fi habituel
  /// n'est peut-être coupé que quelques secondes.
  Future<void> open() => start(createWifi: true);

  Future<void> start({bool createWifi = false}) async {
    unawaited(ref.read(notificationsProvider).prepare());
    await _release();
    final generation = _generation;
    state = const ReceiveStarting();
    PairingServer? server;
    try {
      final hotspot = switch (ref.read(hotspotControllerProvider)) {
        final HotspotOn on => on,
        _ => null,
      };
      final found = await ref.read(localNetworkProvider).addresses();
      // Celui qui rejoint le point d'accès doit essayer cette adresse d'abord.
      final own = hotspot?.addresses.where(found.contains) ?? const [];
      final addresses = {...own, ...found}.toList();
      if (generation != _generation) return;
      if (addresses.isEmpty) {
        if (createWifi && await ref.read(localWifiProvider).canHost()) {
          if (generation != _generation) return;
          // En cas de réussite, il relance lui-même la réception.
          await ref.read(hotspotControllerProvider.notifier).start();
        }
        if (generation != _generation) return;
        state = const ReceiveNoNetwork();
        _watch = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _followNetwork(const []),
        );
        return;
      }
      final local = await ref.read(localDeviceProvider.future);
      final group = ref.read(groupNetworkProvider);
      if (generation != _generation) return;
      server = await PairingServer.start(
        local,
        now: ref.read(clockProvider),
        onTransfer: ref.read(transferControllerProvider.notifier).receive,
        onGroup: ref.read(groupsControllerProvider.notifier).serve,
        preferredPorts: [
          // Sur un Wi-Fi KATCHI, les autres savent où frapper.
          if (addresses.any(group.contains)) group.port,
          PairingServer.usualPort(local.identity.fingerprint),
        ],
      );
      if (generation != _generation) return await server.close();
      _server = server;
      final pairing = ref.read(pairingControllerProvider.notifier);
      server.codes.listen(pairing.showIncoming);
      server.codeFailures.listen(pairing.incomingFailed);
      server.paired.listen((paired) {
        // Le secret a servi : en préparer un autre.
        _publish(renew: true);
        pairing.incomingPaired(paired);
      });

      server.renewInvitation();
      state = ReceiveReady(
        deviceName: local.name,
        qrData: server.qrPayload(addresses, wifi: hotspot?.access).encode(),
        wifi: hotspot?.access,
        qrExpiresAt: server.invitation.expiresAt,
        addresses: addresses,
        port: server.port,
        announcement: Announcement.pending,
      );
      final record = ServiceRecord(
        name: local.name,
        port: server.port,
        platform: local.platform,
        addresses: addresses,
      );
      // Sans attendre : le système peut poser une question à l'utilisateur.
      unawaited(_announce(record));
      unawaited(_announceByBluetooth(record));
      _watch = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _followNetwork(addresses),
      );
    } on Object {
      if (generation != _generation) return;
      await _release();
      state = const ReceiveFailed();
    }
  }

  Future<void> _announce(ServiceRecord record) async {
    final generation = _generation;
    ServiceHandle? handle;
    Announcement result;
    try {
      handle = await ref.read(serviceDiscoveryProvider).advertise(record);
      result = Announcement.active;
    } on LocalNetworkDenied {
      result = Announcement.denied;
    } on Object {
      result = Announcement.unavailable;
    }
    if (generation != _generation) return await handle?.call();
    _stopAdvertising = handle;
    _publish(announcement: result);
  }

  Future<void> _announceByBluetooth(ServiceRecord record) async {
    final generation = _generation;
    if (!await ref.read(bluetoothControllerProvider.notifier).isUsable()) {
      return;
    }
    if (generation != _generation) return;
    try {
      final handle = await ref
          .read(bluetoothDiscoveryProvider)
          .advertise(record);
      if (generation != _generation) return await handle();
      _stopBluetooth = handle;
    } on Object {
      // Complément seulement : le réseau et le QR Code suffisent.
    }
  }

  Future<void> stop() async {
    // Prévenir l'expéditeur : sinon il attendrait une reprise.
    await ref.read(transferControllerProvider.notifier).endReception();
    await suspend();
    await ref.read(hotspotControllerProvider.notifier).stop();
  }

  /// Comme [stop], mais garde le Wi-Fi créé ici : ceux qui l'ont rejoint le
  /// retrouvent quand la personne revient dans KATCHI.
  Future<void> suspend() async {
    await _release();
    state = const ReceiveInactive();
  }

  void renewQr() => _publish(renew: true);

  void _publish({bool renew = false, Announcement? announcement}) {
    final server = _server;
    final current = state;
    if (server == null || current is! ReceiveReady) return;
    if (renew) server.renewInvitation();
    state = ReceiveReady(
      deviceName: current.deviceName,
      qrData: server.qrPayload(current.addresses, wifi: current.wifi).encode(),
      wifi: current.wifi,
      qrExpiresAt: server.invitation.expiresAt,
      addresses: current.addresses,
      port: current.port,
      announcement: announcement ?? current.announcement,
    );
  }

  /// Changement de Wi-Fi : le QR Code et l'annonce ne valent plus rien.
  Future<void> _followNetwork(List<String> known) async {
    final generation = _generation;
    final List<String> current;
    try {
      current = await ref.read(localNetworkProvider).addresses();
    } on Object {
      return;
    }
    if (generation != _generation || setEquals({...current}, {...known})) {
      return;
    }
    // Redémarrer couperait un transfert qui passe peut-être par une autre
    // carte réseau : le prochain contrôle s'en chargera.
    final transfers = ref.read(transferControllerProvider.notifier);
    if (transfers.isBusy && !transfers.isInterrupted) return;
    await start();
  }

  Future<void> _release() async {
    _generation++;
    _watch?.cancel();
    _watch = null;
    final server = _server;
    final stops = [_stopAdvertising, _stopBluetooth];
    _server = null;
    _stopAdvertising = _stopBluetooth = null;
    for (final stop in stops) {
      try {
        await stop?.call();
      } on Object {
        // L'annonce disparaîtra d'elle-même.
      }
    }
    await server?.close();
  }
}

final receiveControllerProvider =
    NotifierProvider<ReceiveController, ReceiveState>(ReceiveController.new);

final receiveStateProvider = Provider<ReceiveState>(
  (ref) => ref.watch(receiveControllerProvider),
);

final receiveActionsProvider = Provider<ReceiveActions?>((ref) {
  final controller = ref.watch(receiveControllerProvider.notifier);
  final transfers = ref.watch(transferControllerProvider.notifier);
  return ReceiveActions(
    start: controller.open,
    stop: controller.stop,
    renewQr: controller.renewQr,
    accept: (_) => transfers.accept(),
    refuse: (_) => transfers.refuse(),
  );
});
