import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SizedBox, Text, decodeImageFromList;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:katchi/app/app.dart';
import 'package:katchi/core/background.dart';
import 'package:katchi/core/models/device.dart';
import 'package:katchi/core/models/file_item.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/core/notifications.dart';
import 'package:katchi/core/services.dart';
import 'package:katchi/features/devices/local_device.dart';
import 'package:katchi/network/discovery/bluetooth_discovery.dart';
import 'package:katchi/network/discovery/service_discovery.dart';
import 'package:katchi/network/local_network.dart';
import 'package:katchi/network/katchi_wifi.dart';
import 'package:katchi/network/local_wifi.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/network/transport/message_channel.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/security/secret_store.dart';
import 'package:katchi/storage/android_files.dart';
import 'package:katchi/storage/app_library.dart';
import 'package:katchi/storage/local_store.dart';
import 'package:katchi/storage/media_library.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/previews.dart';
import 'package:crypto/crypto.dart';
import 'package:katchi/transfer/engine/system_digest.dart';
import 'package:katchi/transfer/engine/hash_worker.dart';
import 'package:katchi/storage/android_hash.dart';
import 'package:katchi/storage/received_files.dart';
import 'package:katchi/storage/system_storage.dart';
import 'package:katchi/transfer/protocol/manifest.dart';
import 'package:katchi/transfer/engine/receive_task.dart';
import 'package:katchi/transfer/engine/send_task.dart';
import 'package:katchi/transfer/engine/transfer_task.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../test/transfer/relay.dart';
import 'apercus.dart';

/// Vrais services du système : trousseau, mDNS et connexions TLS sur la carte
/// réseau. Les deux rôles tournent sur la même machine ; l'essai entre deux
/// appareils reste à faire à la main.
/// Lancer : flutter test integration_test -d (macos, windows ou un téléphone)
/// Comme après la première ouverture : le prénom n'est plus demandé.
LocalStore _openedBefore() =>
    LocalStore.temporary()..saveSetting('prénom demandé', 'oui');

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

  test('vrai transfert, enregistré dans le dossier du système', () async {
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android => DevicePlatform.android,
      TargetPlatform.iOS => DevicePlatform.ios,
      TargetPlatform.macOS => DevicePlatform.macos,
      _ => DevicePlatform.windows,
    };
    final storage = await systemReceivedFiles(platform);
    final folder = switch (platform) {
      DevicePlatform.android => '/storage/emulated/0/Download/KATCHI',
      DevicePlatform.ios => (await getApplicationDocumentsDirectory()).path,
      _ => '${(await getDownloadsDirectory())!.path}/KATCHI',
    };
    final work = await Directory.systemTemp.createTemp('katchi');
    addTearDown(() => work.delete(recursive: true));
    final mark = DateTime.now().millisecondsSinceEpoch;
    final content = Uint8List.fromList(
      List.generate(12 * 1024 * 1024 + 7, (i) => (i * 31 + i ~/ 977) & 255),
    );
    await File('${work.path}/Vidéo $mark.mp4').writeAsBytes(content);
    final course = Directory('${work.path}/Cours $mark');
    await Directory('${course.path}/sous/vide').create(recursive: true);
    await File('${course.path}/sous/notes.txt').writeAsString('été');
    final picked = await const SystemOutgoingFiles().fromPaths([
      '${work.path}/Vidéo $mark.mp4',
      course.path,
    ]);

    final receiver = await device('Essai');
    final sender = await device('Client');
    ReceiveTask? task;
    var accept = true;
    final server = await PairingServer.start(
      receiver,
      onTransfer: (channel, _) async {
        final current = task = ReceiveTask(storage: storage);
        await current.run(
          channel,
          await greetSender(channel),
          onRequest: current.accept,
        );
      },
    );
    addTearDown(server.close);
    Future<void> send() async {
      final files = mergeOutgoing(picked);
      final outgoing = SendTask(
        files: accept
            ? files
            : [
                // Assez lent pour être annulé avant la fin.
                for (final SourceFile(:entry, :open) in files)
                  SourceFile(
                    entry: entry,
                    open: (start) => open(start).asyncMap(
                      (piece) => Future.delayed(
                        const Duration(milliseconds: 20),
                        () => piece,
                      ),
                    ),
                  ),
              ],
      );
      final channel = await const PairingClient().openTransfer(
        sender,
        address: (await const SystemLocalNetwork().addresses()).first,
        port: server.port,
        expected: receiver.identity.fingerprint,
      );
      if (!accept) {
        unawaited(
          outgoing.updates
              .firstWhere((u) => u.transferredBytes > 0)
              .then((_) => outgoing.cancel(), onError: (_) {}),
        );
      }
      await outgoing.run(channel);
    }

    final clock = Stopwatch()..start();
    await send();
    debugPrint(
      'débit : ${content.length / 1000 ~/ clock.elapsedMilliseconds} Mo/s',
    );
    expect(task!.totalBytes, content.length + utf8.encode('été').length);
    Future<List<int>> read(String path) => File('$folder/$path').readAsBytes();
    expect(listEquals(await read('Vidéo $mark.mp4'), content), isTrue);
    expect(utf8.decode(await read('Cours $mark/sous/notes.txt')), 'été');
    expect(
      Directory('$folder/Cours $mark/sous/vide').existsSync(),
      isTrue,
      reason: 'dossier vide',
    );

    // Un deuxième envoi n'écrase ni ne complète le premier.
    await send();
    expect(utf8.decode(await read('Cours $mark (2)/sous/notes.txt')), 'été');
    expect(listEquals(await read('Vidéo $mark.mp4'), content), isTrue);

    // Un envoi annulé ne laisse rien.
    List<String> all() => [
      for (final item in Directory(folder).listSync(recursive: true))
        if (item.path.contains('$mark')) item.path,
    ]..sort();
    final before = all();
    accept = false;
    await expectLater(send(), throwsA(isA<TransferStopped>()));
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(all(), before);
    for (final path in before.reversed) {
      try {
        FileSystemEntity.isDirectorySync(path)
            ? Directory(path).deleteSync()
            : File(path).deleteSync();
      } on FileSystemException catch (error) {
        debugPrint('nettoyage : $error');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('lecture d’un document Android bloc par bloc', () async {
    final file = File('${Directory.systemTemp.path}/document.bin');
    await file.writeAsBytes(List.generate(2500, (i) => i & 255));
    final blocks = await readAndroidDocument(
      file.uri.toString(),
      blockSize: 1000,
    ).toList();
    expect(blocks.map((b) => b.length), [1000, 1000, 500]);
    expect(blocks.expand((b) => b).toList(), await file.readAsBytes());
    await expectLater(
      readAndroidDocument('content://absent/1').toList(),
      throwsA(isA<MissingFile>()),
    );
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('coupure en plein fichier, puis reprise', () async {
    final platform = ProviderContainer().read(devicePlatformProvider);
    final storage = await systemReceivedFiles(platform);
    final work = await Directory.systemTemp.createTemp('katchi');
    addTearDown(() => work.delete(recursive: true));
    final name = 'Reprise ${DateTime.now().millisecondsSinceEpoch}.bin';
    final content = Uint8List(48 * 1024 * 1024);
    for (var i = 0; i < content.length; i += 512) {
      content[i] = i >> 9;
    }
    await File('${work.path}/$name').writeAsBytes(content);
    final picked = await const SystemOutgoingFiles().fromPaths([
      '${work.path}/$name',
    ]);
    final receiver = await device('Essai');
    final sender = await device('Client');
    final task = ReceiveTask(storage: storage);
    final server = await PairingServer.start(
      receiver,
      onTransfer: (channel, _) async {
        final first = await greetSender(channel);
        if (first['t'] == 'resume' && task.opens(first['token'])) {
          task.resumeOn(channel);
          return await channel.closed;
        }
        await task.run(channel, first, onRequest: task.accept);
      },
    );
    addTearDown(server.close);
    final relay = await Relay.start(server.port);
    addTearDown(relay.close);
    Future<MessageChannel> connect() => const PairingClient().openTransfer(
      sender,
      address: '127.0.0.1',
      port: relay.port,
      expected: receiver.identity.fingerprint,
    );
    final thresholds = [4 * 1024 * 1024, 20 * 1024 * 1024];
    task.updates.listen((update) {
      if (thresholds.isNotEmpty && update.transferredBytes > thresholds.first) {
        thresholds.removeAt(0);
        relay.cut();
      }
    });
    await SendTask(files: mergeOutgoing(picked))
        .run(await connect(), reconnect: connect);
    expect(relay.cuts, 2);
    final folder = switch (platform) {
      DevicePlatform.android => '/storage/emulated/0/Download/KATCHI',
      DevicePlatform.ios => (await getApplicationDocumentsDirectory()).path,
      _ => '${(await getDownloadsDirectory())!.path}/KATCHI',
    };
    final copy = File('$folder/$name');
    expect(listEquals(await copy.readAsBytes(), content), isTrue);
    await copy.delete();
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('historique écrit dans le dossier de l’application', () async {
    final folder = await getApplicationSupportDirectory();
    final file = File('${folder.path}/essai.db');
    if (file.existsSync()) file.deleteSync();
    TransferRecord record() => TransferRecord(
      direction: TransferDirection.send,
      peerName: 'Été',
      outcome: TransferOutcome.completed,
      fileCount: 1,
      bytes: 1,
      finishedAt: DateTime(2026),
    );
    LocalStore.open(file)
      ..addRecord(record())
      ..close();
    final store = LocalStore.open(file);
    expect(store.history().single.peerName, 'Été');
    store.close();
    file.deleteSync();
  });

  test('notifications : préparation sans erreur', () async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Échoue si l'icône manque.
      expect(
        await FlutterLocalNotificationsPlugin().initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('ic_notification'),
          ),
        ),
        isTrue,
      );
    } else {
      final notifications = LocalNotifications();
      await notifications.prepare().timeout(
        const Duration(seconds: 5),
        onTimeout: () => debugPrint('le système attend une réponse'),
      );
      if (defaultTargetPlatform == TargetPlatform.windows) {
        await notifications.show(KatchiNotification.result, 'Essai', 'KATCHI');
        await notifications.dismiss(KatchiNotification.result);
      }
    }
  });

  test('service de transfert Android : présent, puis retiré', () async {
    // Par le canal lui-même, pour voir une éventuelle erreur.
    const channel = MethodChannel('katchi/background');
    const title = 'Essai en arrière-plan';
    final plugin = FlutterLocalNotificationsPlugin();
    Future<void> until({required bool shown}) async {
      final clock = Stopwatch()..start();
      while (clock.elapsed < const Duration(seconds: 25)) {
        final active = await plugin.getActiveNotifications();
        if (active.any((n) => n.title == title) == shown) {
          return debugPrint(
            'service ${shown ? 'visible' : 'retiré'} après '
            '${clock.elapsed.inSeconds} s',
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      fail('service ${shown ? 'jamais visible' : 'jamais retiré'}');
    }

    await channel.invokeMethod<void>('begin', {'title': title});
    await channel.invokeMethod<void>('progress', {
      'percent': 42,
      'text': '42 %',
    });
    // Android attend jusqu'à dix secondes avant de montrer un service bref.
    await until(shown: true);
    await channel.invokeMethod<void>('end');
    await until(shown: false);
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('aide du système pendant un transfert', () async {
    const background = SystemTransferBackground();
    // Transferts finis aussitôt lancés : Android tuait alors l'application.
    for (var i = 0; i < 5; i++) {
      await background.begin('Essai');
      await background.progress(1, '1 %');
      await background.end();
    }
    await Future<void>.delayed(const Duration(seconds: 12));
  });

  test('point d’accès : créé, ou refus expliqué', () async {
    final wifi = ProviderContainer().read(localWifiProvider);
    final android = defaultTargetPlatform == TargetPlatform.android;
    final wanted = KatchiWifi.of(
      fingerprint: List.filled(32, 9),
      name: 'Galaxy de Essai',
    ).access;
    expect(await wifi.canHost(), android);
    if (!android) {
      await expectLater(wifi.host(wanted), throwsA(isA<WifiException>()));
      return;
    }
    // Un émulateur n'a pas toujours de puce capable de créer un réseau.
    try {
      final access = await wifi
          .host(wanted)
          .timeout(const Duration(seconds: 60));
      debugPrint(
        'point d’accès créé : ${access.ssid}, 5 GHz : ${access.fast}, '
        'adresses : ${await const SystemLocalNetwork().addresses()}',
      );
      expect(access.isValid, isTrue);
      await wifi.stopHosting();
    } on WifiException catch (error) {
      debugPrint(
        'point d’accès refusé par l’émulateur : ${error.failure.name}',
      );
      expect(error.failure, isNot(WifiFailure.permission));
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  // Les machines de GitHub n'ont pas de carte Wi-Fi : la réponse doit rester
  // claire. Avec une carte, on lit les vrais réseaux.
  test('Wi-Fi proches : vus, ou refus expliqué', () async {
    final wifi = ProviderContainer().read(localWifiProvider);
    final sight = await wifi.sight();
    debugPrint('Wi-Fi proches : ${sight.name}, ${await wifi.canJoin()}');
    if (defaultTargetPlatform == TargetPlatform.android) {
      expect(sight, WifiSight.unsupported);
      return;
    }
    try {
      debugPrint('Wi-Fi lus : ${(await wifi.scan()).length}');
    } on WifiException catch (error) {
      debugPrint('Wi-Fi non lus : ${error.failure.name}');
    }
    await expectLater(
      wifi.join(
        const WifiAccess(
          ssid: 'DIRECT-KA-KATCHI-0000',
          passphrase: 'katchi0000',
        ),
      ),
      sight == WifiSight.unsupported ? throwsA(isA<WifiException>()) : anything,
    );
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Bluetooth : réponse claire, avec ou sans matériel', () async {
    final status = await const SystemBluetoothDiscovery().authorize().timeout(
      const Duration(seconds: 15),
      onTimeout: () {
        debugPrint('le système attend une réponse pour le Bluetooth');
        return BluetoothStatus.denied;
      },
    );
    debugPrint('Bluetooth : ${status.name}');
    if (status != BluetoothStatus.ready) return;
    try {
      final stop = await const SystemBluetoothDiscovery().advertise(
        const ServiceRecord(
          name: 'Essai',
          port: 50000,
          platform: DevicePlatform.android,
          addresses: ['192.168.1.2'],
        ),
      );
      debugPrint('Bluetooth : annonce démarrée');
      await stop();
    } on Object catch (error) {
      debugPrint('Bluetooth : annonce impossible, $error');
    }
  });

  test('nom réel de l’appareil', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final platform = container.read(devicePlatformProvider);
    final name = await container.read(systemDeviceNameProvider.future);
    debugPrint('nom lu : $name');
    final shown = defaultDeviceName(name, platform, List.filled(32, 0));
    expect(shown, isNot('${platform.label} 100'), reason: 'nom de secours');
  });

  test('lecture d’un document Android à partir d’une position', () async {
    final file = File('${Directory.systemTemp.path}/position.bin');
    await file.writeAsBytes(List.generate(2500, (i) => i & 255));
    final rest = await readAndroidDocument(
      file.uri.toString(),
      start: 1300,
    ).toList();
    expect(
      rest.expand((b) => b).toList(),
      (await file.readAsBytes()).sublist(1300),
    );
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('galerie du téléphone : liste, vignette et lecture', () async {
    const library = AndroidMediaLibrary();
    for (final (kind, name) in [
      (MediaKind.image, 'essai.png'),
      (MediaKind.audio, 'essai.wav'),
    ]) {
      expect(await library.access(kind), MediaAccess.all, reason: name);
      final found = await library.list(kind, offset: 0, limit: 50);
      debugPrint('galerie : ${found.map((m) => m.file.name)}');
      final media = found.firstWhere((media) => media.file.name == name);
      final item = const AndroidOutgoingFiles().fromMedia(media.file);
      final blocks = await item.files.single.open(0).toList();
      expect(blocks.expand((b) => b).length, media.file.bytes);
      if (kind == MediaKind.image) {
        final thumbnail = await library.thumbnail(media.file.id, 256);
        expect(thumbnail, isNotEmpty);
      }
      expect(
        await library.list(kind, offset: found.length, limit: 50),
        isEmpty,
      );
    }
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('galerie : tous les types ensemble', () async {
    const library = AndroidMediaLibrary();
    expect(await library.access(MediaKind.all), MediaAccess.all);
    final found = await library.list(MediaKind.all, offset: 0, limit: 50);
    debugPrint('tout : ${found.map((m) => (m.file.name, m.file.id))}');
    for (final (name, place) in [
      ('essai.png', '/images/'),
      ('essai.wav', '/audio/'),
    ]) {
      final file = found.firstWhere((media) => media.file.name == name).file;
      expect(file.id, contains(place));
      final item = const AndroidOutgoingFiles().fromMedia(file);
      final blocks = await item.files.single.open(0).toList();
      expect(blocks.expand((b) => b).length, file.bytes);
    }
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('application en morceaux : listée, envoyée, reçue, installée', () async {
    const library = AndroidAppLibrary();
    final apps = await library.installed();
    debugPrint('applications : ${apps.map((a) => (a.label, a.parts.length))}');
    expect(apps.map((app) => app.package), contains('com.fasosoft.katchi'));
    final app = apps.firstWhere((app) => app.label == 'Essai KATCHI');
    expect(app.parts, hasLength(2));
    expect(await library.icon(app.package), isNotEmpty);

    // Même chemin que pour un vrai transfert : lecture, puis rangement.
    final files = mergeOutgoing([const AndroidOutgoingFiles().fromMedia(app)]);
    final batch = await (await systemReceivedFiles(DevicePlatform.android))
        .begin(app.bytes);
    for (final file in files) {
      final output = await batch.createFile(file.entry.path, grouped: true);
      var written = 0;
      await for (final block in file.open(0)) {
        written += block.length;
        await output.write(Uint8List.fromList(block));
      }
      expect(written, file.entry.size);
      await output.keep();
    }
    expect(await library.received(), isEmpty, reason: 'encore incomplète');
    await batch.keepGroup(rootOf(files.first.entry.path));
    await batch.close();

    final received = (await library.received()).firstWhere(
      (received) => received.name == 'Essai KATCHI',
    );
    expect(received.uris, hasLength(2));
    expect(received.icon, isNotEmpty);
    expect(received.state, AppState.installed);
    expect(await library.canInstall(), isTrue);
    expect(await library.install(received), InstallOutcome.installed);
  }, skip: defaultTargetPlatform != TargetPlatform.android);

  test('rangement réel : gardé, complété, relu, puis introuvable', () async {
    final platform = ProviderContainer().read(devicePlatformProvider);
    final files = await systemReceivedFiles(platform);
    final mark = DateTime.now().millisecondsSinceEpoch;
    final folder = 'Essai $mark';
    Future<void> put(ReceivedBatch batch, String path, List<int> bytes) async {
      final output = await batch.createFile(path);
      await output.write(Uint8List.fromList(bytes));
      await output.keep();
    }

    final first = await files.begin(100);
    await put(first, '$folder/a.txt', [1, 2, 3]);
    await put(first, 'seul $mark.txt', [4, 5]);
    // Celui-ci reste en route : il ne doit laisser aucune trace.
    final lost = await first.createFile('$folder/perdu.txt');
    await lost.write(Uint8List.fromList([9]));
    await lost.close();
    await first.close();

    final second = await files.begin(100, places: first.places);
    await put(second, '$folder/b.txt', [6]);
    await second.close();
    expect(second.places[folder], first.places[folder]);
    debugPrint('emplacements : ${second.places}');

    final place = first.places['seul $mark.txt']!;
    expect(await files.exists(place), isTrue);
    expect(await files.exists(first.places[folder]!), isTrue);
    final source = (await files.source(place))!;
    final OutgoingFiles outgoing = platform == DevicePlatform.android
        ? const AndroidOutgoingFiles()
        : const SystemOutgoingFiles();
    final again = (await outgoing.fromPaths([source])).single;
    expect(again.item.name, 'seul $mark.txt');
    expect(again.item.bytes, 2);
    expect(await again.files.single.open(1).expand((b) => b).toList(), [5]);

    final root = platform == DevicePlatform.android
        ? '/storage/emulated/0/Download/KATCHI'
        : File(source).parent.path;
    if (platform == DevicePlatform.android) {
      // La fin d'une réception montre la vignette de ce qui vient d'arriver.
      final icon = await rootBundle.load('assets/tchi/show_fixe.webp');
      final batch = await files.begin(icon.lengthInBytes);
      final name = 'vignette $mark.webp';
      await put(batch, name, icon.buffer.asUint8List());
      await batch.close();
      final received = (await files.source(batch.places[name]!))!;
      expect(
        await const AndroidMediaLibrary().thumbnail(received, 256),
        isNotEmpty,
      );
      await File('$root/$name').delete();
    }
    expect(
      [
        await for (final file in Directory('$root/$folder').list())
          file.uri.pathSegments.last,
      ]..sort(),
      ['a.txt', 'b.txt'],
    );
    await File('$root/seul $mark.txt').delete();
    if (platform != DevicePlatform.android) {
      await expectLater(files.open(place), throwsA(isA<MissingFile>()));
    }
    await Directory('$root/$folder').delete(recursive: true);
  });

  test('aperçus : page, image de vidéo, pochette', () async {
    final platform = ProviderContainer().read(devicePlatformProvider);
    final files = await systemReceivedFiles(platform);
    final previews = SystemPreviews(platform);
    final folder = 'Aperçus ${DateTime.now().millisecondsSinceEpoch}';
    final made = <String, String>{};
    for (final MapEntry(key: name, value: text) in previewFiles.entries) {
      final bytes = base64Decode(text);
      final batch = await files.begin(bytes.length);
      final path = '$folder $name';
      final output = await batch.createFile(path);
      await output.write(bytes);
      await output.keep();
      await batch.close();
      final source = (await files.source(batch.places[path]!))!;
      final preview = await previews.of(
        FileItem.file(id: source, name: name, bytes: bytes.length),
      );
      if (preview != null) {
        // Flutter doit savoir l'afficher.
        final image = await decodeImageFromList(preview);
        made[name] = '${image.width} x ${image.height}';
      }
      final real = platform == DevicePlatform.android
          ? '/storage/emulated/0/Download/KATCHI/$path'
          : source;
      await File(real).delete();
    }
    debugPrint('aperçus : $made');
    // Windows ne montre un PDF que si une application l'y aide.
    expect(
      made.keys,
      containsAll(switch (platform) {
        DevicePlatform.android => [
          'page.pdf',
          'film.mp4',
          'pochette.mp3',
          'diapo.pptx',
        ],
        DevicePlatform.windows => [
          'film.mp4',
          'pochette.mp3',
          'diapo.pptx',
          'photo.jpg',
        ],
        _ => ['page.pdf', 'film.mp4', 'pochette.mp3', 'diapo.pptx'],
      }),
    );
  });

  test('empreintes : le système et Dart disent la même chose', () async {
    final platform = ProviderContainer().read(devicePlatformProvider);
    final native = await (platform == DevicePlatform.android
        ? AndroidHash.start()
        : HashWorker.start());
    addTearDown(native.stop);
    if (platform == DevicePlatform.android) {
      expect(native, isA<AndroidHash>());
    } else {
      expect(RunningDigest(), isNot(isA<DartDigest>()));
    }
    final block = Uint8List.fromList(
      List.generate(1 << 20, (i) => (i * 31) & 0xFF),
    );
    final whole = BytesBuilder();
    // Plusieurs fichiers à la suite, dont un vide.
    for (final count in [0, 1, 3]) {
      whole.clear();
      for (var i = 0; i < count; i++) {
        await native.add(block);
        whole.add(block);
      }
      expect(await native.finish(), sha256.convert(whole.toBytes()).bytes);
    }
    final clock = Stopwatch()..start();
    for (var i = 0; i < 200; i++) {
      await native.add(block);
    }
    await native.finish();
    debugPrint('empreintes : ${209715 ~/ clock.elapsedMilliseconds} Mo/s');
  });

  test('la mise en veille est suspendue puis rétablie', () async {
    await WakelockPlus.enable();
    expect(await WakelockPlus.enabled, isTrue);
    await WakelockPlus.disable();
    expect(await WakelockPlus.enabled, isFalse);
  });

  testWidgets('l’application affiche un vrai QR Code', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWith((_) => _openedBefore())],
        child: const KatchiApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Recevoir').first);
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.byType(PrettyQrView).evaluate().isNotEmpty) break;
    }
    expect(find.byType(PrettyQrView), findsOneWidget);
    expect(find.text('Prêt à recevoir'), findsOneWidget);
  });

  // Le vrai Wi-Fi de l'émulateur est caché à KATCHI : seules comptent les
  // adresses apparues ensuite, donc celles du Wi-Fi qu'elle crée elle-même.
  testWidgets('sans réseau, Recevoir crée le Wi-Fi et montre le code', (
    tester,
  ) async {
    final android = defaultTargetPlatform == TargetPlatform.android;
    final before = await const SystemLocalNetwork().addresses();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localNetworkProvider.overrideWithValue(_NewNetworks({...before})),
          localStoreProvider.overrideWith((_) => _openedBefore()),
        ],
        child: const KatchiApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Appareils à proximité'), findsOneWidget);
    await tester.tap(find.text('Recevoir').first);
    String? outcome;
    for (var i = 0; i < 120 && outcome == null; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.byType(PrettyQrView).evaluate().isNotEmpty) outcome = 'prêt';
      if (find.text('Réessayer').evaluate().isNotEmpty) outcome = 'refusé';
    }
    debugPrint('Recevoir sans réseau : $outcome');
    if (outcome == null) {
      final texts = tester.widgetList<Text>(find.byType(Text));
      debugPrint('avant : $before');
      debugPrint('après : ${await const SystemLocalNetwork().addresses()}');
      debugPrint('écran : ${[for (final text in texts) text.data]}');
    }
    // Laisser finir l'image animée de Tchi avant la fin de l'essai.
    addTearDown(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    if (!android) {
      expect(outcome, 'refusé');
      await tester.pumpWidget(const SizedBox.shrink());
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      return;
    }
    expect(outcome, isNotNull);
    if (outcome == 'prêt') {
      expect(find.textContaining('Un téléphone scanne'), findsOneWidget);
      final created = {...await const SystemLocalNetwork().addresses()}
          .difference({...before});
      expect(created, isNotEmpty);
      // Sur un petit écran, il faut faire défiler jusqu'au bouton.
      await tester.ensureVisible(find.text('Arrêter'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Arrêter'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Appareils à proximité'), findsOneWidget);
      // Le Wi-Fi habituel peut revenir avec une autre adresse : seule compte
      // la disparition de celle du Wi-Fi créé. Le système met quelques secondes à retirer l'adresse.
      final watch = Stopwatch()..start();
      var left = <String>{};
      do {
        await tester.pump(const Duration(seconds: 1));
        left = {...await const SystemLocalNetwork().addresses()};
      } while (left.intersection(created).isNotEmpty &&
          watch.elapsed < const Duration(seconds: 40));
      debugPrint(
        'après l’arrêt : $left, créé : $created, '
        '${watch.elapsed.inSeconds} s',
      );
      expect(left.intersection(created), isEmpty);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

class _NewNetworks implements LocalNetwork {
  _NewNetworks(this.hidden);

  final Set<String> hidden;

  @override
  Future<List<String>> addresses() async => [
    for (final address in await const SystemLocalNetwork().addresses())
      if (!hidden.contains(address)) address,
  ];
}
