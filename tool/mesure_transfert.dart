// Mesure le moteur de transfert avec un gros fichier, sur une seule machine.
// dart compile exe tool/mesure_transfert.dart -o /tmp/mesure
// /tmp/mesure <Mio> <dossier de travail>
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';

import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/storage/received_files.dart';
import 'package:katchi/transfer/engine/receive_task.dart';
import 'package:katchi/transfer/engine/send_task.dart';
import 'package:katchi/transfer/protocol/manifest.dart';

Future<void> main(List<String> arguments) async {
  final size = int.parse(arguments[0]) * 1024 * 1024;
  final work = Directory(arguments[1]);
  final source = File('${work.path}/source.bin');
  final file = await source.open(mode: FileMode.write);
  await file.truncate(size);
  await file.close();

  Future<LocalDevice> device(String name) async => LocalDevice(
    identity: await DeviceIdentity.generate(),
    name: name,
    platform: DevicePlatform.windows,
  );
  final receiver = await device('B');
  final storage = DirectoryReceivedFiles(
    label: '',
    locate: () async => Directory('${work.path}/recus'),
    openFolder: null,
  );
  final server = await PairingServer.start(
    receiver,
    onTransfer: (channel, _) async {
      final task = ReceiveTask(storage: storage);
      await task.run(
        channel,
        await greetSender(channel),
        onRequest: task.accept,
      );
    },
  );
  for (final block in [256 * 1024, 1024 * 1024, 4 * 1024 * 1024]) {
    if (block != 1024 * 1024 && arguments.length < 3) continue;
    final channel = await const PairingClient().openTransfer(
      await device('A'),
      address: '127.0.0.1',
      port: server.port,
      expected: receiver.identity.fingerprint,
    );
    final clock = Stopwatch()..start();
    final memory = <int>[];
    final sampling = Timer.periodic(
      const Duration(seconds: 3),
      (_) => memory.add(ProcessInfo.currentRss ~/ 1000000),
    );
    await SendTask(
      files: [
        SourceFile(
          entry: ManifestEntry.file('gros.bin', size),
          open: source.openRead,
        ),
      ],
      blockSize: block,
    ).run(channel);
    sampling.cancel();
    final seconds = clock.elapsedMilliseconds / 1000;
    print(
      'blocs ${block ~/ 1024} Kio : ${seconds.toStringAsFixed(1)} s, '
      '${(size / 1e6 / seconds).toStringAsFixed(0)} Mo/s, '
      'mémoire en Mo toutes les 3 s : $memory',
    );
  }
  exit(0);
}
