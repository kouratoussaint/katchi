import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/secret_store.dart';

/// Vrais services du système : trousseau, mDNS et connexions TLS sur la carte
/// réseau. Les deux rôles tournent sur la même machine ; l'essai entre deux
/// appareils reste à faire à la main.
/// Lancer : flutter test integration_test -d (macos, windows ou un téléphone)
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<LocalDevice> device(String name) async => LocalDevice(
    identity: await DeviceIdentity.generate(),
    name: name,
    platform: DevicePlatform.macos,
  );

  test('le stockage sécurisé conserve une identité', () async {
    const store = SystemSecretStore();
    final identity = await DeviceIdentity.generate();
    await store.write('katchi.essai', identity.serialize());
    final read = await store.read('katchi.essai');
    expect(DeviceIdentity.deserialize(read!).fingerprint, identity.fingerprint);
  });

  test('association par QR Code sur la carte réseau', () async {
    final addresses = await const SystemLocalNetwork().addresses();
    expect(addresses, isNotEmpty);
    final server = await PairingServer.start(await device('Essai'));
    addTearDown(server.close);
    final paired = await const PairingClient().pairWithQr(
      await device('Client'),
      server.qrPayload(addresses),
    );
    expect(paired.device.name, 'Essai');
  });

  test('annonce mDNS retrouvée puis jointe', () async {
    const discovery = BonsoirServiceDiscovery();
    final name = 'Essai ${DateTime.now().millisecondsSinceEpoch}';
    final server = await PairingServer.start(await device(name));
    addTearDown(server.close);
    final stop = await discovery.advertise(
      ServiceRecord(
        name: name,
        port: server.port,
        platform: DevicePlatform.macos,
      ),
    );
    addTearDown(stop);
    final found = await discovery
        .browse()
        .where((e) => e is ServiceFound && e.record.name == name)
        .cast<ServiceFound>()
        .firstWhere((e) => e.record.addresses.any(isLocalAddress))
        .timeout(const Duration(seconds: 30));
    expect(found.record.port, server.port);
    final reached = await const PairingClient().probe(
      found.record.addresses.firstWhere(isLocalAddress),
      found.record.port,
    );
    expect(reached.device.name, name);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
