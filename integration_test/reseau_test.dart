import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:katchi/app/app.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/secret_store.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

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

  test(
    'annonce mDNS retrouvée puis jointe',
    () async {
      const discovery = BonsoirServiceDiscovery();
      final name = 'Essai ${DateTime.now().millisecondsSinceEpoch}';
      final server = await PairingServer.start(await device(name));
      addTearDown(server.close);
      final stop = await discovery.advertise(
        ServiceRecord(
          name: name,
          port: server.port,
          platform: DevicePlatform.macos,
          addresses: await const SystemLocalNetwork().addresses(),
        ),
      );
      addTearDown(stop);
      final found = await discovery
          .browse()
          .map((event) {
            // Utile pour comprendre un échec sur une machine distante.
            debugPrint(switch (event) {
              ServiceFound(:final record) =>
                'trouvé ${record.name} ${record.addresses} ${record.port}',
              _ => '$event',
            });
            return event;
          })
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
    },
    timeout: const Timeout(Duration(seconds: 60)),
    // Les Mac virtuels de GitHub gardent les annonces mDNS pour eux : même un
    // programme Apple minimal n'y trouve rien (vérifié le 25/12/2026).
    skip: const bool.fromEnvironment('SANS_MDNS'),
  );

  testWidgets('l’application affiche un vrai QR Code', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: KatchiApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recevoir').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Rendre visible'));
    await tester.tap(find.text('Rendre visible'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.byType(PrettyQrView).evaluate().isNotEmpty) break;
    }
    expect(find.byType(PrettyQrView), findsOneWidget);
    expect(find.textContaining('Port '), findsOneWidget);
  });
}
