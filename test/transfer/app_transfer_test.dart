import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/received_files.dart';

import '../network/fakes.dart';

/// Deux applications complètes s'échangent de vrais fichiers.
void main() {
  late Directory base;
  late FakeLan lan;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('katchi');
    lan = FakeLan();
  });
  tearDown(() => base.delete(recursive: true));

  ProviderContainer app(String name, {FakeLan? network}) {
    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(MemoryStore()),
        localNetworkProvider.overrideWithValue(FakeNetwork()),
        serviceDiscoveryProvider.overrideWithValue(
          FakeDiscovery(network ?? lan),
        ),
        devicePlatformProvider.overrideWithValue(DevicePlatform.macos),
        systemDeviceNameProvider.overrideWith((_) => name),
        outgoingFilesProvider.overrideWithValue(const SystemOutgoingFiles()),
        keepAwakeProvider.overrideWithValue((_) async {}),
        receivedFilesProvider.overrideWith(
          (ref) => DirectoryReceivedFiles(
            label: 'Téléchargements/KATCHI',
            locate: () async => Directory('${base.path}/$name'),
            open: (_) async {},
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    for (final provider in <ProviderListenable<Object?>>[
      discoveryProvider,
      receiveStateProvider,
      pairingStateProvider,
      pairedIdsProvider,
      sendSelectionProvider,
      transferControllerProvider,
      transferActionsProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
    return container;
  }

  Future<void> until(bool Function() condition) async {
    for (var i = 0; i < 400; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('condition jamais atteinte');
  }

  Future<void> choose(ProviderContainer app, String name, int size) async {
    final file = File('${base.path}/$name');
    await file.writeAsBytes(Uint8List(size)..fillRange(0, size, 7));
    await app.read(selectionControllerProvider.notifier).addPaths([file.path]);
  }

  /// Associe par QR Code ; le téléphone voit ensuite le Mac.
  Future<Device> pair(ProviderContainer phone, ProviderContainer mac) async {
    final controller = mac.read(receiveControllerProvider.notifier);
    if (!controller.isRunning) await controller.start();
    final qr = (mac.read(receiveStateProvider) as ReceiveReady).qrData;
    await phone.read(pairingControllerProvider.notifier).pairWithQr(qr);
    await phone.read(discoveryControllerProvider.notifier).start();
    Device? found() => switch (phone.read(discoveryProvider)) {
      DiscoveryResults(devices: [final device, ...]) => device,
      _ => null,
    };
    await until(() => found() != null);
    return found()!;
  }

  void sendTo(ProviderContainer app, Device device) =>
      app.read(sendActionsProvider)!.sendTo(device);
  List<IncomingRequest> requests(ProviderContainer app) =>
      app.read(incomingRequestsProvider);
  TransferRecord? last(ProviderContainer app) => app.read(lastResultProvider);
  ReceiveActions receive(ProviderContainer app) =>
      app.read(receiveActionsProvider)!;

  test('choisir, envoyer, accepter, recevoir', () async {
    final phone = app('Téléphone');
    final mac = app('Mac');
    final device = await pair(phone, mac);
    await choose(phone, 'photo.jpg', 300000);
    expect(phone.read(sendSelectionProvider).checked.single.bytes, 300000);

    sendTo(phone, device);
    await until(() => requests(mac).isNotEmpty);
    final request = requests(mac).single;
    expect(request.sender.name, 'Téléphone');
    expect(request.items.single.name, 'photo.jpg');
    expect(
      phone.read(activeTransferProvider)!.status,
      TransferStatus.waitingForApproval,
    );
    // Rien n'est écrit avant l'accord.
    expect(Directory('${base.path}/Mac').existsSync(), isFalse);

    receive(mac).accept!(request);
    await until(() => last(mac) != null && last(phone) != null);
    for (final side in [phone, mac]) {
      expect(last(side)!.outcome, TransferOutcome.completed);
      expect(last(side)!.bytes, 300000);
      expect(side.read(activeTransferProvider), isNull);
      expect(side.read(transferBusyProvider), isFalse);
    }
    expect(last(mac)!.savedIn, 'Téléchargements/KATCHI');
    expect(File('${base.path}/Mac/photo.jpg').lengthSync(), 300000);
    // Ce qui est parti quitte la sélection.
    expect(phone.read(sendSelectionProvider).items, isEmpty);

    // Un accord ne vaut que pour un envoi : le suivant repose la question.
    await choose(phone, 'photo.jpg', 10);
    sendTo(phone, device);
    await until(() => requests(mac).isNotEmpty);
    receive(mac).refuse!(requests(mac).single);
    await until(() => last(phone)!.outcome == TransferOutcome.refused);
    expect(phone.read(sendSelectionProvider).items, hasLength(1));
    expect(File('${base.path}/Mac/photo (2).jpg').existsSync(), isFalse);
  });

  test('le destinataire associé reste proposé sans recherche mDNS', () async {
    final phone = app('Téléphone', network: FakeLan());
    final mac = app('Mac');
    expect((await pair(phone, mac)).name, 'Mac');
  });

  test('un appareil non associé doit d’abord être vérifié', () async {
    final phone = app('Téléphone');
    final mac = app('Mac');
    await mac.read(receiveControllerProvider.notifier).start();
    await phone.read(discoveryControllerProvider.notifier).start();
    await until(
      () => switch (phone.read(discoveryProvider)) {
        DiscoveryResults(:final devices) => devices.isNotEmpty,
        _ => false,
      },
    );
    await choose(phone, 'a.txt', 5);
    final device =
        (phone.read(discoveryProvider) as DiscoveryResults).devices.single;
    sendTo(phone, device);
    await until(
      () =>
          mac.read(pairingStateProvider) is PairingComparing &&
          phone.read(pairingStateProvider) is PairingComparing,
    );
    expect(requests(mac), isEmpty);
    for (final side in [mac, phone]) {
      side.read(pairingControllerProvider.notifier).decide(identical: true);
    }
    // L'envoi suit l'association, sans tout recommencer.
    await until(() => requests(mac).isNotEmpty);
    expect(phone.read(pairingStateProvider), isA<PairingIdle>());
  });

  test('association oubliée par l’autre : refus, puis nouvelle demande de '
      'vérification', () async {
    final phone = app('Téléphone');
    final mac = app('Mac');
    final device = await pair(phone, mac);
    final sender = mac.read(pairedDevicesProvider).values.single.device;
    mac.read(pairedDevicesProvider.notifier).remove(sender);
    await choose(phone, 'a.txt', 5);
    sendTo(phone, device);
    await until(() => last(phone) != null);
    expect(last(phone)!.failure, TransferFailure.notPaired);
    expect(requests(mac), isEmpty);
    phone.read(transferActionsProvider)!.retry!();
    await until(() => mac.read(pairingStateProvider) is PairingComparing);
    mac.read(pairingControllerProvider.notifier).close();
    await until(() => phone.read(pairingStateProvider) is PairingFailed);
  });

  test('un appareil occupé refuse une deuxième demande', () async {
    final phone = app('Téléphone');
    final tablet = app('Tablette');
    final mac = app('Mac');
    final device = await pair(phone, mac);
    await pair(tablet, mac);
    await choose(phone, 'a.txt', 5);
    await choose(tablet, 'b.txt', 5);
    sendTo(phone, device);
    await until(() => requests(mac).isNotEmpty);
    sendTo(tablet, device);
    await until(() => last(tablet) != null);
    expect(last(tablet)!.failure, TransferFailure.busy);
    expect(requests(mac).single.sender.name, 'Téléphone');
  });

  test('arrêter la réception pendant une demande la retire', () async {
    final phone = app('Téléphone');
    final mac = app('Mac');
    final device = await pair(phone, mac);
    await choose(phone, 'a.txt', 5);
    sendTo(phone, device);
    await until(() => requests(mac).isNotEmpty);
    await mac.read(receiveControllerProvider.notifier).stop();
    await until(() => last(phone) != null && requests(mac).isEmpty);
    expect(last(phone)!.failure, TransferFailure.connectionLost);
    expect(mac.read(transferBusyProvider), isFalse);
  });

  test('un élément illisible est expliqué, sans perdre la sélection', () async {
    final phone = app('Téléphone');
    await choose(phone, 'a.txt', 5);
    await phone.read(selectionControllerProvider.notifier).addPaths([
      '${base.path}/absent',
    ]);
    final selection = phone.read(sendSelectionProvider);
    expect(selection.problem, isNotNull);
    expect(selection.adding, isFalse);
    expect(selection.items, hasLength(1));
  });
}
