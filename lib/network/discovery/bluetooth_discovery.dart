import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import '../pairing/pairing_models.dart';
import 'service_discovery.dart';

enum BluetoothStatus { ready, denied, off, unsupported }

/// Découverte par Bluetooth à basse énergie, en complément du réseau.
///
/// L'appareil qui reçoit y publie seulement ce qu'il annonce déjà sur le Wi-Fi :
/// nom, type, adresses locales et port. Aucun secret, aucune empreinte, aucun
/// fichier. Comme pour mDNS, ce n'est qu'un indice : l'appareil n'est dit
/// joignable qu'après une connexion chiffrée réussie.
abstract interface class BluetoothDiscovery {
  /// Demande l'autorisation si besoin.
  Future<BluetoothStatus> authorize();
  Future<ServiceHandle> advertise(ServiceRecord record);
  Stream<DiscoveryEvent> browse();
}

/// Fiche lisible par les appareils proches.
Uint8List encodeBluetoothRecord(ServiceRecord record) =>
    utf8.encode(jsonEncode({'nom': record.name, ...recordAttributes(record)}));

/// Nul si la fiche est incomplète ou ne vient pas de KATCHI.
ServiceRecord? decodeBluetoothRecord(String deviceId, List<int> bytes) {
  try {
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    final name = cleanDeviceName(json['nom']! as String);
    if (name == null) return null;
    final record = parseRecord(
      name: '$_keyPrefix$deviceId',
      port: 0,
      hostAddresses: const [],
      attributes: {
        for (final MapEntry(:key, :value) in json.entries)
          if (value is String) key: value,
      },
    );
    return record == null
        ? null
        : ServiceRecord(
            name: record.name,
            label: name,
            port: record.port,
            platform: record.platform,
            addresses: record.addresses,
          );
  } on Object {
    return null;
  }
}

const _keyPrefix = 'bluetooth ';

class SystemBluetoothDiscovery implements BluetoothDiscovery {
  const SystemBluetoothDiscovery();

  // Propres à KATCHI, tirés au hasard.
  static const _service = '7f1d6b52-3a0e-4c0a-9d5b-5a2e8c41b7e3';
  static const _characteristic = '7f1d6b53-3a0e-4c0a-9d5b-5a2e8c41b7e3';

  static const _timeout = Duration(seconds: 12);
  static const _readAgainAfter = Duration(seconds: 30);
  static const _lostAfter = Duration(seconds: 25);

  @override
  Future<BluetoothStatus> authorize() async {
    try {
      await UniversalBle.requestPermissions();
    } on Object {
      return BluetoothStatus.denied;
    }
    // Sur les systèmes Apple, l'état n'est connu qu'après un court instant.
    for (var i = 0; ; i++) {
      final state = await UniversalBle.getBluetoothAvailabilityState();
      switch (state) {
        case AvailabilityState.poweredOn:
          return BluetoothStatus.ready;
        case AvailabilityState.poweredOff:
          return BluetoothStatus.off;
        case AvailabilityState.unauthorized:
          return BluetoothStatus.denied;
        case AvailabilityState.unsupported:
          return BluetoothStatus.unsupported;
        case AvailabilityState.unknown || AvailabilityState.resetting:
          if (i >= 10) return BluetoothStatus.unsupported;
          await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    }
  }

  @override
  Future<ServiceHandle> advertise(ServiceRecord record) async {
    final value = encodeBluetoothRecord(record);
    UniversalBlePeripheral.setReadRequestHandlers(
      (_, _, _, _) => PeripheralReadRequestResult(value: value),
    );
    Future<void> stop() async {
      for (final action in [
        UniversalBlePeripheral.stopAdvertising,
        UniversalBlePeripheral.clearServices,
      ]) {
        try {
          await action();
        } on Object {
          // Bluetooth coupé entre-temps : il n'y a plus rien à arrêter.
        }
      }
    }

    await UniversalBlePeripheral.clearServices();
    try {
      await UniversalBlePeripheral.addService(
        BlePeripheralService(
          uuid: _service,
          characteristics: [
            BlePeripheralCharacteristic(
              uuid: _characteristic,
              properties: [CharacteristicProperty.read],
              permissions: [PeripheralAttributePermission.readable],
            ),
          ],
        ),
        timeout: _timeout,
      );
      // Sans nom dans l'annonce : elle resterait trop longue pour certains
      // téléphones, et le nom figure déjà dans la fiche.
      await UniversalBlePeripheral.startAdvertising(
        services: [_service],
        timeout: _timeout,
      );
    } on Object {
      await stop();
      rethrow;
    }
    return stop;
  }

  @override
  Stream<DiscoveryEvent> browse() {
    late final StreamController<DiscoveryEvent> controller;
    StreamSubscription<BleDevice>? scan;
    Timer? cleaning;
    final seen = <String, DateTime>{};
    final read = <String, DateTime>{};
    final waiting = <String>[];
    var reading = false;

    /// Une lecture à la fois : plusieurs connexions Bluetooth se gênent.
    Future<void> readNext() async {
      if (reading) return;
      reading = true;
      while (waiting.isNotEmpty && !controller.isClosed) {
        final id = waiting.removeAt(0);
        final record = await _read(id);
        // Un échec est retenté plus tôt qu'une fiche déjà lue.
        read[id] = record == null
            ? DateTime.now().subtract(_readAgainAfter * 0.7)
            : DateTime.now();
        if (record != null && !controller.isClosed) {
          controller.add(ServiceFound(record));
        }
      }
      reading = false;
    }

    controller = StreamController<DiscoveryEvent>(
      onListen: () async {
        scan = UniversalBle.scanStream.listen((device) {
          final id = device.deviceId;
          final now = DateTime.now();
          seen[id] = now;
          final last = read[id];
          if (waiting.contains(id) ||
              (last != null && now.difference(last) < _readAgainAfter)) {
            return;
          }
          read[id] = now;
          waiting.add(id);
          unawaited(readNext());
        });
        cleaning = Timer.periodic(const Duration(seconds: 5), (_) {
          final limit = DateTime.now().subtract(_lostAfter);
          seen.removeWhere((id, last) {
            if (last.isAfter(limit)) return false;
            read.remove(id);
            controller.add(ServiceLost('$_keyPrefix$id'));
            return true;
          });
        });
        try {
          await UniversalBle.startScan(
            scanFilter: ScanFilter(withServices: [_service]),
          );
        } on Object catch (error) {
          if (!controller.isClosed) controller.addError(error);
        }
      },
      onCancel: () async {
        cleaning?.cancel();
        await scan?.cancel();
        try {
          await UniversalBle.stopScan();
        } on Object {
          // Bluetooth coupé entre-temps.
        }
        unawaited(controller.close());
      },
    );
    return controller.stream;
  }

  static Future<ServiceRecord?> _read(String id) async {
    try {
      await UniversalBle.connect(id, timeout: _timeout);
      try {
        await UniversalBle.discoverServices(id, timeout: _timeout);
        final bytes = await UniversalBle.read(
          id,
          _service,
          _characteristic,
          timeout: _timeout,
        );
        return decodeBluetoothRecord(id, bytes);
      } finally {
        await UniversalBle.disconnect(id, timeout: _timeout);
      }
    } on Object {
      return null;
    }
  }
}
