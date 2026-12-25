import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/pairing/pairing_models.dart';

import 'fakes.dart';

/// Deux applications complètes, reliées par de vraies connexions TLS locales.
void main() {
  final lan = FakeLan();

  ProviderContainer app(
    String name,
    DevicePlatform platform, {
    FakeNetwork? network,
    MemoryStore? store,
    bool denied = false,
  }) {
    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(store ?? MemoryStore()),
        localNetworkProvider.overrideWithValue(network ?? FakeNetwork()),
        serviceDiscoveryProvider.overrideWithValue(
          FakeDiscovery(lan, permissionDenied: denied),
        ),
        devicePlatformProvider.overrideWithValue(platform),
        localStoreProvider.overrideWith((_) => LocalStore.temporary()),
        localWifiProvider.overrideWithValue(FakeWifi()),
        bluetoothDiscoveryProvider.overrideWithValue(FakeBluetooth()),
        transferBackgroundProvider.overrideWithValue(FakeBackground()),
        notificationsProvider.overrideWithValue(FakeNotifications()),
        systemDeviceNameProvider.overrideWith((_) => name),
      ],
    );
    addTearDown(container.dispose);
    for (final provider in [
      discoveryProvider,
      receiveStateProvider,
      pairingStateProvider,
      pairedIdsProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
    return container;
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 200; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('condition jamais atteinte');
  }

  List<Device> devices(ProviderContainer app) =>
      switch (app.read(discoveryProvider)) {
        DiscoveryResults(:final devices) => devices,
        _ => const [],
      };

  test('visible, trouvé, associé par code, puis disparu', () async {
    final mac = app('Mac', DevicePlatform.macos);
    final phone = app('Téléphone', DevicePlatform.android);
    await mac.read(receiveControllerProvider.notifier).start();
    expect(mac.read(receiveStateProvider), isA<ReceiveReady>());

    await phone.read(discoveryControllerProvider.notifier).start();
    await until(() => devices(phone).isNotEmpty);
    expect(devices(phone).single.name, 'Mac');

    final pairing = phone
        .read(pairingControllerProvider.notifier)
        .pairWithDevice(devices(phone).single);
    await until(
      () =>
          mac.read(pairingStateProvider) is PairingComparing &&
          phone.read(pairingStateProvider) is PairingComparing,
    );
    final onMac = mac.read(pairingStateProvider) as PairingComparing;
    final onPhone = phone.read(pairingStateProvider) as PairingComparing;
    expect(onMac.code, onPhone.code);
    expect(onMac.peer.name, 'Téléphone');
    expect(phone.read(pairedIdsProvider), isEmpty);

    mac.read(pairingControllerProvider.notifier).decide(identical: true);
    expect(phone.read(pairedIdsProvider), isEmpty);
    phone.read(pairingControllerProvider.notifier).decide(identical: true);
    await pairing;
    expect(phone.read(pairingStateProvider), isA<PairingSucceeded>());
    expect(phone.read(pairedIdsProvider), {devices(phone).single.id});
    await until(() => mac.read(pairedIdsProvider).isNotEmpty);

    await mac.read(receiveControllerProvider.notifier).stop();
    await until(() => devices(phone).isEmpty);
  });

  test('associé par QR Code, qui est aussitôt remplacé', () async {
    final mac = app('Mac', DevicePlatform.macos);
    final phone = app('Téléphone', DevicePlatform.android);
    await mac.read(receiveControllerProvider.notifier).start();
    final qr = (mac.read(receiveStateProvider) as ReceiveReady).qrData;
    await phone.read(pairingControllerProvider.notifier).pairWithQr(qr);
    expect(phone.read(pairingStateProvider), isA<PairingSucceeded>());
    await until(() => mac.read(pairingStateProvider) is PairingSucceeded);
    expect((mac.read(receiveStateProvider) as ReceiveReady).qrData, isNot(qr));
  });

  test('une annonce sans appareil joignable n’est jamais affichée', () async {
    final phone = app('Téléphone', DevicePlatform.android);
    final mac = app('Mac', DevicePlatform.macos);
    await mac.read(receiveControllerProvider.notifier).start();
    final real = lan.services['Mac']!;
    lan.add(
      ServiceRecord(
        name: 'Fantôme',
        port: 1,
        platform: real.platform,
        addresses: real.addresses,
      ),
    );
    addTearDown(() => lan.remove('Fantôme'));
    await phone.read(discoveryControllerProvider.notifier).start();
    await until(() => devices(phone).isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(devices(phone).map((d) => d.name), ['Mac']);
  });

  test('la recherche reprend seule après un accord tardif', () async {
    final phone = app('Téléphone', DevicePlatform.ios);
    final mac = app('Mac', DevicePlatform.macos);
    await mac.read(receiveControllerProvider.notifier).start();
    await phone.read(discoveryControllerProvider.notifier).start();
    await until(() => devices(phone).isNotEmpty);
    lan.emit(const LocalNetworkPending());
    await until(
      () => phone.read(discoveryProvider) is DiscoveryPermissionNeeded,
    );
    // Une nouvelle annonce ne masque pas la demande d'autorisation.
    lan.add(lan.services['Mac']!);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(phone.read(discoveryProvider), isA<DiscoveryPermissionNeeded>());
    lan.emit(const DiscoveryStarted());
    await until(() => devices(phone).isNotEmpty);
  });

  test('un appareil ne se trouve pas lui-même', () async {
    final mac = app('Mac', DevicePlatform.macos);
    await mac.read(receiveControllerProvider.notifier).start();
    await mac.read(discoveryControllerProvider.notifier).start();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(devices(mac), isEmpty);
  });

  test('sans réseau, ou autorisation refusée', () async {
    final offline = app(
      'A',
      DevicePlatform.ios,
      network: FakeNetwork(const []),
    );
    await offline.read(discoveryControllerProvider.notifier).start();
    await offline.read(receiveControllerProvider.notifier).start();
    expect(offline.read(discoveryProvider), isA<DiscoveryNoNetwork>());
    expect(offline.read(receiveStateProvider), isA<ReceiveNoNetwork>());

    final denied = app('B', DevicePlatform.ios, denied: true);
    await denied.read(discoveryControllerProvider.notifier).start();
    await until(
      () => denied.read(discoveryProvider) is DiscoveryPermissionNeeded,
    );
    await denied.read(receiveControllerProvider.notifier).start();
    ReceiveReady ready() => denied.read(receiveStateProvider) as ReceiveReady;
    // Le QR Code est utilisable avant même la réponse du système.
    expect(ready().qrData, startsWith('katchi://pair'));
    await until(() => ready().announcement == Announcement.denied);
  });

  test('l’identité est conservée, sauf si le trousseau est fermé', () async {
    final store = MemoryStore();
    Future<LocalDevice> open(MemoryStore store) => app(
      'X',
      DevicePlatform.windows,
      store: store,
    ).read(localDeviceProvider.future);
    final first = await open(store);
    expect(
      (await open(store)).identity.fingerprint,
      first.identity.fingerprint,
    );

    final locked = app(
      'X',
      DevicePlatform.windows,
      store: MemoryStore(broken: true),
    );
    await locked.read(localDeviceProvider.future);
    expect(locked.read(localDeviceProvider.notifier).persisted, isFalse);
  });

  test('fermer la fenêtre pendant la comparaison vaut refus', () async {
    final mac = app('Mac', DevicePlatform.macos);
    final phone = app('Téléphone', DevicePlatform.android);
    await mac.read(receiveControllerProvider.notifier).start();
    final ready = mac.read(receiveStateProvider) as ReceiveReady;
    final pairing = phone
        .read(pairingControllerProvider.notifier)
        .pairWithAddress('127.0.0.1', ready.port);
    await until(() => mac.read(pairingStateProvider) is PairingComparing);
    await until(() => phone.read(pairingStateProvider) is PairingComparing);
    mac.read(pairingControllerProvider.notifier).close();
    await pairing;
    final state = phone.read(pairingStateProvider);
    expect((state as PairingFailed).failure, PairingFailure.refused);
    expect(mac.read(pairedIdsProvider), isEmpty);
  });
}
