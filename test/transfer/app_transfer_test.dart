import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/features/devices/trusted_state.dart';
import 'package:katchi/features/history/history_state.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:katchi/features/devices/devices_state.dart';
import 'package:katchi/features/pairing/pairing_state.dart';
import 'package:katchi/features/receive/hotspot_state.dart';
import 'package:katchi/features/receive/receive_state.dart';
import 'package:katchi/features/send/send_state.dart';
import 'package:katchi/features/settings/bluetooth_state.dart';
import 'package:katchi/features/transfers/received_file_state.dart';
import 'package:katchi/features/transfers/transfers_state.dart';
import 'package:katchi/network/discovery/bluetooth_discovery.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/features/devices/auto_receive.dart';
import 'package:katchi/features/devices/nearby_wifi.dart';
import 'package:katchi/network/katchi_wifi.dart';
import 'package:katchi/network/local_wifi.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/received_files.dart';

import '../network/fakes.dart';
import 'relay.dart';

/// Deux applications complètes s'échangent de vrais fichiers.
void main() {
  final opened = <String>[];
  setUp(opened.clear);
  late Directory base;
  late FakeLan lan;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('katchi');
    lan = FakeLan();
  });
  tearDown(() => base.delete(recursive: true));

  /// Le même [secrets] et le même nom font la même installation, rouverte.
  ProviderContainer app(
    String name, {
    FakeLan? network,
    MemoryStore? secrets,
    FakeNotifications? notifications,
    FakeNetwork? addresses,
    FakeWifi? wifi,
    GroupNetwork? group,
    FakeBluetooth? bluetooth,
    FakeBackground? background,
    bool visible = true,
  }) {
    final container = ProviderContainer(
      overrides: [
        secretStoreProvider.overrideWithValue(secrets ?? MemoryStore()),
        localStoreProvider.overrideWith((ref) {
          final store = LocalStore.open(File('${base.path}/$name.db'));
          ref.onDispose(store.close);
          return store;
        }),
        localWifiProvider.overrideWithValue(wifi ?? FakeWifi()),
        if (group != null) groupNetworkProvider.overrideWithValue(group),
        bluetoothDiscoveryProvider.overrideWithValue(
          bluetooth ?? FakeBluetooth(),
        ),
        transferBackgroundProvider.overrideWithValue(
          background ?? FakeBackground(),
        ),
        notificationsProvider.overrideWithValue(
          notifications ?? FakeNotifications(),
        ),
        appVisibleProvider.overrideWithValue(() => visible),
        windowShownProvider.overrideWithValue(() => true),
        localNetworkProvider.overrideWithValue(addresses ?? FakeNetwork()),
        serviceDiscoveryProvider.overrideWithValue(
          FakeDiscovery(network ?? lan),
        ),
        devicePlatformProvider.overrideWithValue(DevicePlatform.macos),
        systemDeviceNameProvider.overrideWith((_) => name),
        outgoingFilesProvider.overrideWithValue(const SystemOutgoingFiles()),
        keepAwakeProvider.overrideWithValue((_) async {}),
        standByProvider.overrideWithValue(null),
        receivedFilesProvider.overrideWith(
          (ref) => DirectoryReceivedFiles(
            label: 'Téléchargements/KATCHI',
            locate: () async => Directory('${base.path}/$name'),
            openFolder: (_) async {},
            openFile: (file) async => opened.add(file.path),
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
      trustedDevicesProvider,
      historyProvider,
      hotspotStateProvider,
      bluetoothStateProvider,
      nearbyWifiProvider,
    ]) {
      container.listen(provider, (_, _) {});
    }
    return container;
  }

  /// Large : sur une machine chargée, un gros fichier prend son temps.
  Future<void> until(bool Function() condition) async {
    final caller = StackTrace.current;
    for (var i = 0; i < 2400; i++) {
      if (condition()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('condition jamais atteinte\n$caller');
  }

  Future<void> choose(ProviderContainer app, String name, int size) async {
    final file = File('${base.path}/$name');
    await file.writeAsBytes(Uint8List(size)..fillRange(0, size, 7));
    await app.read(selectionControllerProvider.notifier).addPaths([file.path]);
  }

  /// Associe par QR Code ; le téléphone voit ensuite le Mac.
  /// Avec [relay], le téléphone ne connaît le Mac qu'à travers ce câble.
  Future<Device> pair(
    ProviderContainer phone,
    ProviderContainer mac, {
    Future<Relay> Function(int port)? relay,
  }) async {
    final controller = mac.read(receiveControllerProvider.notifier);
    if (!controller.isRunning) await controller.start();
    final ready = mac.read(receiveStateProvider) as ReceiveReady;
    var qr = ready.qrData;
    if (relay != null) {
      final payload = QrPayload.parse(qr);
      qr = QrPayload(
        addresses: const ['127.0.0.1'],
        port: (await relay(ready.port)).port,
        fingerprint: payload.fingerprint,
        secret: payload.secret,
      ).encode();
    }
    await phone.read(pairingControllerProvider.notifier).pairWithQr(qr);
    expect(phone.read(pairingStateProvider), isA<PairingSucceeded>());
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

  test(
    'arrêté en route : le reste seulement repart, puis s’ouvre',
    timeout: const Timeout(Duration(minutes: 3)),
    () async {
      final phone = app('Téléphone');
      final mac = app('Mac');
      final device = await pair(phone, mac);
      await choose(phone, 'a.jpg', 1000);
      await choose(phone, 'b.jpg', 2000);
      await choose(phone, 'gros.zip', 120 * 1024 * 1024);
      sendTo(phone, device);
      await until(() => requests(mac).isNotEmpty);
      expect(requests(mac).single.alreadyHere, 0);
      receive(mac).accept!(requests(mac).single);
      await until(
        () =>
            (mac.read(activeTransferProvider)?.transferredBytes ?? 0) > 5000000,
      );
      mac.read(transferActionsProvider)!.cancel();
      await until(() => last(mac) != null && last(phone) != null);
      for (final side in [phone, mac]) {
        final record = last(side)!;
        expect(record.outcome, TransferOutcome.cancelled);
        expect(record.keptFiles, 2);
        expect(record.isPartial, isTrue);
        expect(record.items.map((item) => item.doneAt != null), [
          true,
          true,
          false,
        ]);
      }
      expect(last(mac)!.savedIn, isNotNull);
      expect(File('${base.path}/Mac/a.jpg').existsSync(), isTrue);
      expect(File('${base.path}/Mac/gros.zip').existsSync(), isFalse);
      final arrivedAt = last(mac)!.items.first.doneAt;

      phone.read(transferActionsProvider)!.retry!();
      await until(() => requests(mac).isNotEmpty);
      expect(requests(mac).single.alreadyHere, 3000);
      receive(mac).accept!(requests(mac).single);
      await until(() => last(phone)!.outcome == TransferOutcome.completed);
      await until(() => last(mac)!.outcome == TransferOutcome.completed);
      expect(
        Directory('${base.path}/Mac')
            .listSync()
            .map((f) => f.uri.pathSegments.last)
            .toList()
          ..sort(),
        ['a.jpg', 'b.jpg', 'gros.zip'],
      );
      expect(last(mac)!.items.first.doneAt, arrivedAt);
      expect(phone.read(sendSelectionProvider).items, isEmpty);

      // Le détail gardé dans l'historique permet d'ouvrir et de renvoyer.
      final id = mac.read(historyProvider).first.id!;
      final (record, _) = mac.read(shareProvider(id))!;
      final item = record.items.first;
      final actions = mac.read(receivedFileActionsProvider);
      expect(await actions.open(item.place!), isNull);
      expect(opened.single, endsWith('/Mac/a.jpg'));
      expect(await actions.forward(item.place!), isNull);
      expect(mac.read(sendSelectionProvider).checked.single.name, 'a.jpg');
      File('${base.path}/Mac/a.jpg').deleteSync();
      expect(await actions.open(item.place!), contains('plus là'));
    },
  );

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
          mac.read(pairingStateProvider) is PairingCode &&
          phone.read(pairingStateProvider) is PairingCode,
    );
    expect(requests(mac), isEmpty);
    final shown = phone.read(pairingStateProvider) as PairingCode;
    mac.read(pairingControllerProvider.notifier).enterCode(shown.code!);
    // L'envoi suit l'association, une fois la question de confiance réglée.
    await until(() => phone.read(pairingStateProvider) is PairingSucceeded);
    phone.read(pairingControllerProvider.notifier).close();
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
    await until(() => mac.read(pairingStateProvider) is PairingCode);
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
    expect(last(phone)!.outcome, TransferOutcome.refused);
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

  group('Lot 05', () {
    late Relay relay;
    Future<Relay> wire(int port) async {
      relay = await Relay.start(port);
      addTearDown(relay.close);
      return relay;
    }

    /// Envoie un gros fichier et rend la main quand il est bien parti.
    Future<void> startBig(
      ProviderContainer phone,
      ProviderContainer mac,
    ) async {
      final device = await pair(phone, mac, relay: wire);
      await choose(phone, 'gros.bin', 90 * 1024 * 1024);
      sendTo(phone, device);
      await until(() => requests(mac).isNotEmpty);
      receive(mac).accept!(requests(mac).single);
      await until(
        () =>
            (mac.read(activeTransferProvider)?.transferredBytes ?? 0) >
            1024 * 1024,
      );
    }

    test(
      'coupure : reprise seule, une ligne d’historique par appareil',
      () async {
        final notifications = FakeNotifications();
        final phone = app('Téléphone', network: FakeLan());
        final mac = app('Mac', notifications: notifications, visible: false);
        await startBig(phone, mac);
        relay.cut();
        await until(
          () =>
              phone.read(activeTransferProvider)?.status ==
              TransferStatus.interrupted,
        );
        await until(() => last(mac) != null && last(phone) != null);
        for (final side in [phone, mac]) {
          expect(last(side)!.outcome, TransferOutcome.completed);
        }
        await until(
          () =>
              phone.read(historyProvider).length == 1 &&
              mac.read(historyProvider).length == 1,
        );
        expect(
          File('${base.path}/Mac/gros.bin').lengthSync(),
          90 * 1024 * 1024,
        );
        expect(notifications.shown.map((n) => n.$2), [
          'Téléphone vous envoie des fichiers',
          'Je ne vois plus Téléphone',
          'Tout est arrivé',
        ]);
        phone.read(clearHistoryProvider)();
        await until(() => phone.read(historyProvider).isEmpty);
      },
    );

    test('réception redémarrée : même port, le transfert continue', () async {
      final phone = app('Téléphone', network: FakeLan());
      final mac = app('Mac');
      await startBig(phone, mac);
      final port = (mac.read(receiveStateProvider) as ReceiveReady).port;
      await mac.read(receiveControllerProvider.notifier).start();
      expect((mac.read(receiveStateProvider) as ReceiveReady).port, port);
      await until(() => last(mac) != null && last(phone) != null);
      expect(last(mac)!.outcome, TransferOutcome.completed);
      expect(last(phone)!.outcome, TransferOutcome.completed);
    });

    test('pause depuis l’écran du destinataire', () async {
      final phone = app('Téléphone', network: FakeLan());
      final mac = app('Mac');
      await startBig(phone, mac);
      mac.read(transferActionsProvider)!.pause!();
      await until(
        () => [phone, mac].every(
          (side) =>
              side.read(activeTransferProvider)?.status ==
              TransferStatus.paused,
        ),
      );
      expect(phone.read(activeTransferProvider)!.bytesPerSecond, isNull);
      phone.read(transferActionsProvider)!.resume!();
      await until(() => last(mac) != null && last(phone) != null);
      expect(last(mac)!.outcome, TransferOutcome.completed);
    });

    test('le jeton d’un appareil ne sert pas à un autre', () async {
      final phone = app('Téléphone', network: FakeLan());
      final tablet = app('Tablette');
      final mac = app('Mac');
      await startBig(phone, mac);
      mac.read(transferActionsProvider)!.pause!();
      await pair(tablet, mac);
      final peer = tablet.read(pairedDevicesProvider).values.single;
      final channel = await const PairingClient().openTransfer(
        await tablet.read(localDeviceProvider.future),
        address: peer.route!.$1,
        port: peer.route!.$2,
        expected: peer.fingerprint,
      );
      expect((await channel.receive())['t'], 'ready');
      channel.send({'t': 'resume', 'token': 'deviné'});
      expect((await channel.receive())['code'], 'expired');
      await channel.close();
      expect(
        mac.read(activeTransferProvider)!.status,
        isNot(TransferStatus.interrupted),
      );
      mac.read(transferActionsProvider)!.cancel();
      await until(() => last(phone) != null);
    });

    test('confiance : conservée après fermeture, accord toujours demandé, '
        'puis retirée', () async {
      final phoneKeys = MemoryStore();
      final macKeys = MemoryStore();
      final firstPhone = app('Téléphone', secrets: phoneKeys);
      final firstMac = app('Mac', secrets: macKeys);
      await pair(firstPhone, firstMac);
      await until(
        () => firstMac.read(pairingStateProvider) is PairingSucceeded,
      );
      for (final side in [firstPhone, firstMac]) {
        await side.read(pairingControllerProvider.notifier).trust();
        expect(side.read(pairingStateProvider), isA<PairingIdle>());
        expect(side.read(trustedDevicesProvider), hasLength(1));
      }
      await firstMac.read(receiveControllerProvider.notifier).stop();
      firstPhone.dispose();
      firstMac.dispose();

      // Réseau qui bloque la recherche : l'adresse connue suffit.
      final phone = app('Téléphone', secrets: phoneKeys, network: FakeLan());
      final mac = app('Mac', secrets: macKeys);
      await mac.read(receiveControllerProvider.notifier).start();
      await until(() => phone.read(pairedIdsProvider).length == 1);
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
      await until(() => requests(mac).isNotEmpty);
      expect(phone.read(pairingStateProvider), isA<PairingIdle>());
      expect(File('${base.path}/Mac/a.txt').existsSync(), isFalse);
      receive(mac).refuse!(requests(mac).single);
      await until(() => last(phone) != null);

      // Dit de confiance sur le Mac : l'envoi arrive sans rien demander.
      final asked = <IncomingRequest>[];
      mac.listen(incomingRequestsProvider, (_, now) => asked.addAll(now));
      await mac.read(setAutoReceiveProvider)(
        mac.read(trustedDevicesProvider).single.device,
        true,
      );
      final refused = last(phone);
      sendTo(phone, device);
      await until(() => !identical(last(phone), refused));
      expect(last(phone)!.outcome, TransferOutcome.completed);
      expect(asked, isEmpty);
      expect(File('${base.path}/Mac/a.txt').lengthSync(), 5);
      await until(() => last(mac)?.outcome == TransferOutcome.completed);
      expect(last(mac)!.items.single.name, 'a.txt');

      // Choix retiré : la demande revient.
      await mac.read(setAutoReceiveProvider)(
        mac.read(trustedDevicesProvider).single.device,
        false,
      );
      final accepted = last(phone);
      await choose(phone, 'b.txt', 5);
      sendTo(phone, device);
      await until(() => requests(mac).isNotEmpty);
      receive(mac).refuse!(requests(mac).single);
      await until(() => !identical(last(phone), accepted));

      // Confiance retirée sur le Mac : l'envoi suivant est refusé.
      mac.read(forgetDeviceProvider)(mac.read(trustedDevicesProvider).single);
      await until(() => mac.read(trustedDevicesProvider).isEmpty);
      sendTo(phone, device);
      await until(() => last(phone)!.failure == TransferFailure.notPaired);
      expect(requests(mac), isEmpty);
    });
  });

  group('Lot 06', () {
    ReceiveReady ready(ProviderContainer app) =>
        app.read(receiveStateProvider) as ReceiveReady;

    test('le système suit le transfert, puis est libéré', () async {
      final background = FakeBackground();
      final phone = app('Téléphone', background: background);
      final mac = app('Mac');
      final device = await pair(phone, mac);
      await choose(phone, 'a.txt', 5);
      sendTo(phone, device);
      await until(() => requests(mac).isNotEmpty);
      receive(mac).accept!(requests(mac).single);
      await until(() => last(phone) != null);
      expect(background.calls.take(2), [
        'Envoi vers Mac',
        'J’attends sa réponse',
      ]);
      expect(background.calls.last, 'fin');
      expect(background.calls.where((c) => c == 'fin'), hasLength(1));
    });

    test(
      'point d’accès : le QR Code suffit à rejoindre et à associer',
      () async {
        final hostNetwork = FakeNetwork(const ['10.1.2.3']);
        final guestNetwork = FakeNetwork(const []);
        final host = app(
          'Téléphone',
          addresses: hostNetwork,
          wifi: FakeWifi(
            hostable: true,
            onHost: () => hostNetwork.current = const ['10.1.2.3', '127.0.0.1'],
          ),
        );
        final wifi = FakeWifi(
          joinable: true,
          onJoin: () => guestNetwork.current = const ['127.0.0.1'],
        );
        final guest = app('Tablette', addresses: guestNetwork, wifi: wifi);
        await host.read(hotspotControllerProvider.notifier).start();
        // La nouvelle adresse passe devant, et le QR Code contient l'accès.
        expect(ready(host).addresses, ['127.0.0.1', '10.1.2.3']);
        expect(ready(host).wifi!.ssid, FakeWifi.access.ssid);

        await guest
            .read(pairingControllerProvider.notifier)
            .pairWithQr(ready(host).qrData);
        expect(wifi.joined.single.passphrase, FakeWifi.access.passphrase);
        expect(guest.read(pairingStateProvider), isA<PairingSucceeded>());

        // Arrêt par le système : l'accès disparaît du QR Code.
        hostNetwork.current = const ['127.0.0.1'];
        (host.read(localWifiProvider) as FakeWifi).stopped.add(null);
        await until(
          () =>
              host.read(hotspotStateProvider) is HotspotOff &&
              host.read(receiveStateProvider) is ReceiveReady,
        );
        expect(ready(host).wifi, isNull);
      },
    );

    test('un appareil ne voit pas le 5 GHz : le Wi-Fi est recréé', () async {
      final network = FakeNetwork(const ['127.0.0.1']);
      late final FakeWifi wifi;
      wifi = FakeWifi(
        hostable: true,
        onHost: () =>
            network.current = ['10.1.2.${wifi.asked.length}', '127.0.0.1'],
      );
      final host = app('Téléphone', addresses: network, wifi: wifi);
      final hotspot = host.read(hotspotControllerProvider.notifier);
      WifiAccess access() =>
          (host.read(hotspotStateProvider) as HotspotOn).access;
      await hotspot.start();
      expect(access().fast, isTrue);
      await hotspot.widen();
      expect(access().fast, isFalse);
      // Le choix reste pour la suite.
      await hotspot.stop();
      await hotspot.start();
      expect(wifi.asked, [true, false, false]);
    });

    test('sans aucun réseau, Recevoir crée le Wi-Fi, puis l’éteint', () async {
      final network = FakeNetwork(const []);
      final wifi = FakeWifi(
        hostable: true,
        onHost: () => network.current = const ['127.0.0.1'],
      );
      final host = app('Téléphone', addresses: network, wifi: wifi);
      final receive = host.read(receiveControllerProvider.notifier);
      await receive.open();
      expect(ready(host).wifi!.ssid, FakeWifi.access.ssid);
      expect(wifi.hosting, isTrue);

      // Un passage dans une autre application garde ce Wi-Fi.
      await receive.suspend();
      expect(wifi.hosting, isTrue);
      await receive.start();
      expect(ready(host).wifi, isNotNull);

      await receive.stop();
      expect(wifi.hosting, isFalse);
      expect(host.read(hotspotStateProvider), isA<HotspotOff>());
      expect(host.read(receiveStateProvider), isA<ReceiveInactive>());
    });

    test(
      'un réseau déjà là, ou un simple redémarrage : pas de Wi-Fi créé',
      () async {
        final wifi = FakeWifi(hostable: true);
        final connected = app('A', wifi: wifi);
        await connected.read(receiveControllerProvider.notifier).open();
        expect(wifi.hosting, isFalse);
        expect(ready(connected).wifi, isNull);

        final offline = app('B', addresses: FakeNetwork(const []), wifi: wifi);
        await offline.read(receiveControllerProvider.notifier).start();
        expect(wifi.hosting, isFalse);
        expect(offline.read(receiveStateProvider), isA<ReceiveNoNetwork>());
      },
    );

    test(
      'création refusée : la raison reste, et rien ne tourne en boucle',
      () async {
        final wifi = FakeWifi(hostable: true, failure: WifiFailure.busy);
        final host = app('A', addresses: FakeNetwork(const []), wifi: wifi);
        await host.read(receiveControllerProvider.notifier).open();
        expect(host.read(receiveStateProvider), isA<ReceiveNoNetwork>());
        expect(
          (host.read(hotspotStateProvider) as HotspotFailed).failure,
          WifiFailure.busy,
        );
      },
    );

    test(
      'arrêter pendant la création : le Wi-Fi ne reste pas allumé',
      () async {
        final network = FakeNetwork(const []);
        // Le système répond, mais l'adresse tarde.
        final wifi = FakeWifi(hostable: true);
        final host = app('A', addresses: network, wifi: wifi);
        final receive = host.read(receiveControllerProvider.notifier);
        final opening = receive.open();
        await until(() => wifi.hosting);
        await receive.stop();
        await opening;
        expect(wifi.hosting, isFalse);
        expect(host.read(hotspotStateProvider), isA<HotspotOff>());
        expect(host.read(receiveStateProvider), isA<ReceiveInactive>());
        // Et l'on peut recommencer.
        network.current = const ['127.0.0.1'];
        await receive.open();
        expect(host.read(receiveStateProvider), isA<ReceiveReady>());
      },
    );

    test(
      'réseau refusé ou impossible : la marche à suivre, puis la suite',
      () async {
        final hostNetwork = FakeNetwork(const []);
        final host = app(
          'Téléphone',
          addresses: hostNetwork,
          wifi: FakeWifi(
            hostable: true,
            onHost: () => hostNetwork.current = const ['127.0.0.1'],
          ),
        );
        await host.read(hotspotControllerProvider.notifier).start();
        for (final wifi in [
          FakeWifi(),
          FakeWifi(joinable: true, failure: WifiFailure.refused),
        ]) {
          final network = FakeNetwork(const []);
          final guest = app(
            'Invité ${wifi.joinable}',
            addresses: network,
            wifi: wifi,
          );
          final pairing = guest.read(pairingControllerProvider.notifier);
          host.read(receiveControllerProvider.notifier).renewQr();
          await pairing.pairWithQr(ready(host).qrData);
          final needed = guest.read(pairingStateProvider) as PairingNeedsWifi;
          expect(needed.access.ssid, FakeWifi.access.ssid);
          // La personne a rejoint le réseau elle-même.
          network.current = const ['127.0.0.1'];
          await pairing.pairWithQr(needed.qrData);
          expect(guest.read(pairingStateProvider), isA<PairingSucceeded>());
          host.read(pairingControllerProvider.notifier).close();
        }
      },
    );

    group('Wi-Fi d’un téléphone, rejoint depuis un ordinateur', () {
      late FakeNetwork phoneNetwork;
      late FakeNetwork macNetwork;
      late FakeWifi macWifi;
      late GroupNetwork group;

      setUp(() {
        phoneNetwork = FakeNetwork(const []);
        macNetwork = FakeNetwork(const []);
        macWifi = FakeWifi(
          view: WifiSight.ask,
          joinable: true,
          onJoin: () => macNetwork.current = const ['127.0.0.9'],
        );
        group = _Group();
      });

      ProviderContainer phone() => app(
        'Galaxy de Awa',
        network: FakeLan(),
        addresses: phoneNetwork,
        group: group,
        wifi: FakeWifi(
          hostable: true,
          keepsName: true,
          onHost: () => phoneNetwork.current = const ['127.0.0.1'],
        ),
      );
      ProviderContainer mac() => app(
        'Mac',
        network: FakeLan(),
        addresses: macNetwork,
        group: group,
        wifi: macWifi,
      );

      test(
        'ordinateur vers téléphone, sans rien taper pour le Wi-Fi',
        () async {
          final host = phone();
          await host.read(receiveControllerProvider.notifier).open();
          final created =
              (host.read(hotspotStateProvider) as HotspotOn).katchi!;
          expect(created.owner, 'Awa');
          expect(created.access.passphrase, 'katchi${created.code}');
          expect(ready(host).port, group.port);

          // La recherche habituelle ne passe pas : seul le Wi-Fi les relie.
          macWifi.around = ['Voisin', created.ssid, 'DIRECT-xy-Imprimante'];
          final guest = mac();
          await guest.read(discoveryControllerProvider.notifier).start();
          await until(
            () => guest.read(nearbyWifiProvider).sight == WifiSight.ask,
          );
          await guest.read(nearbyWifiControllerProvider.notifier).allow();
          expect(guest.read(nearbyWifiProvider).networks, [created]);
          expect(guest.read(wifiOwnerProvider(created)), 'Awa');

          await guest.read(nearbyWifiControllerProvider.notifier).join(created);
          expect(macWifi.joined.single.ssid, created.ssid);
          await until(
            () => switch (guest.read(discoveryProvider)) {
              DiscoveryResults(:final devices) => devices.any(
                (device) => device.name == 'Galaxy de Awa',
              ),
              _ => false,
            },
          );
          expect(guest.read(nearbyWifiProvider).networks, isEmpty);
        },
      );

      test('téléphone vers ordinateur', () async {
        final guest = mac();
        await guest.read(receiveControllerProvider.notifier).open();
        expect(guest.read(receiveStateProvider), isA<ReceiveNoNetwork>());

        final host = phone();
        await host.read(discoveryControllerProvider.notifier).start();
        expect(host.read(discoveryProvider), isA<DiscoveryNoNetwork>());
        macWifi.view = WifiSight.ready;
        // L'ordinateur prend le port commun avant le téléphone, comme sur deux
        // vraies machines.
        final network = KatchiWifi.parse('DIRECT-KA-KATCHI-1234-Awa')!;
        await guest.read(nearbyWifiControllerProvider.notifier).join(network);
        await until(() => guest.read(receiveStateProvider) is ReceiveReady);
        expect(ready(guest).port, group.port);

        await host.read(hotspotControllerProvider.notifier).start();
        await until(
          () => switch (host.read(discoveryProvider)) {
            DiscoveryResults(:final devices) => devices.any(
              (device) => device.name == 'Mac',
            ),
            _ => false,
          },
        );
      });

      test('connexion refusée : la raison, puis un nouvel essai', () async {
        final network = KatchiWifi.parse('DIRECT-KA-KATCHI-1234')!;
        macWifi
          ..view = WifiSight.ready
          ..around = [network.ssid]
          ..failure = WifiFailure.notFound;
        final guest = mac();
        await guest.read(discoveryControllerProvider.notifier).start();
        final wifi = guest.read(nearbyWifiControllerProvider.notifier);
        await wifi.join(network);
        expect(guest.read(nearbyWifiProvider).failed, (
          network,
          WifiFailure.notFound,
        ));
        macWifi.failure = null;
        await wifi.join(network);
        expect(guest.read(nearbyWifiProvider).failed, isNull);
      });
    });

    test('création refusée : raison affichée, réception inchangée', () async {
      final host = app(
        'Téléphone',
        wifi: FakeWifi(hostable: true, failure: WifiFailure.permission),
      );
      await host.read(hotspotControllerProvider.notifier).start();
      expect(
        (host.read(hotspotStateProvider) as HotspotFailed).failure,
        WifiFailure.permission,
      );
      expect(host.read(receiveStateProvider), isA<ReceiveInactive>());
    });

    test('Bluetooth : trouve un appareil que le Wi-Fi cache', () async {
      final air = FakeLan();
      final phone = app(
        'Téléphone',
        network: FakeLan(),
        bluetooth: FakeBluetooth(air: air),
      );
      final mac = app(
        'Mac',
        network: FakeLan(),
        bluetooth: FakeBluetooth(air: air),
      );
      await mac.read(receiveControllerProvider.notifier).start();
      expect(air.services, isEmpty, reason: 'éteint par défaut');
      for (final side in [phone, mac]) {
        await side.read(bluetoothControllerProvider.notifier).setEnabled(true);
      }
      await until(() => air.services.isNotEmpty);
      await phone.read(discoveryControllerProvider.notifier).start();
      DiscoveryResults results() =>
          phone.read(discoveryProvider) as DiscoveryResults;
      await until(() => results().devices.isNotEmpty);
      expect(results().devices.single.name, 'Mac');
      expect(results().nearby, isEmpty);

      // Annoncé mais muet : proche, jamais présenté comme disponible.
      air.add(
        decodeBluetoothRecord(
          'xx',
          encodeBluetoothRecord(
            const ServiceRecord(
              name: 'PC du bureau',
              port: 9,
              platform: DevicePlatform.windows,
              addresses: ['127.0.0.1'],
            ),
          ),
        )!,
      );
      await until(() => results().nearby.isNotEmpty);
      expect(results().nearby.single.name, 'PC du bureau');
      expect(results().devices, hasLength(1));

      await mac.read(receiveControllerProvider.notifier).stop();
      expect(air.services.values.map((r) => r.label), ['PC du bureau']);
    });

    test('Bluetooth refusé reste éteint ; éteint, il attend', () async {
      final radio = FakeBluetooth(status: BluetoothStatus.denied);
      final keys = MemoryStore();
      final phone = app('Téléphone', bluetooth: radio, secrets: keys);
      final controller = phone.read(bluetoothControllerProvider.notifier);
      await controller.setEnabled(true);
      expect(phone.read(bluetoothStateProvider).enabled, isFalse);
      expect(
        phone.read(bluetoothStateProvider).problem,
        BluetoothStatus.denied,
      );
      radio.status = BluetoothStatus.off;
      await controller.setEnabled(true);
      expect(phone.read(bluetoothStateProvider).enabled, isTrue);
      expect(await controller.isUsable(), isFalse);
      radio.status = BluetoothStatus.ready;
      expect(await controller.isUsable(), isTrue);
      phone.dispose();
      final again = app('Téléphone', bluetooth: radio, secrets: keys);
      await again.read(localStoreProvider.future);
      expect(again.read(bluetoothStateProvider).enabled, isTrue);
    });
  });
}

/// Le réseau d'un Wi-Fi KATCHI, sur cette seule machine.
class _Group extends GroupNetwork {
  _Group() : super(prefix: '127.0.0.', port: 40000 + Random().nextInt(9000));

  @override
  Future<List<String>> neighbours() async => const ['127.0.0.9'];
}
