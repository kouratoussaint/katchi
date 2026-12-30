// Mesure chaque étape d'un envoi dans une vraie application, écran animé.
// flutter build <cible> --release -t tool/mesure_app.dart
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/storage/android_files.dart';
import 'package:katchi/storage/android_hash.dart';
import 'package:katchi/storage/received_files.dart';
import 'package:katchi/transfer/engine/hash_worker.dart';
import 'package:katchi/transfer/engine/receive_task.dart';
import 'package:katchi/transfer/engine/send_task.dart';
import 'package:katchi/transfer/protocol/manifest.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Screen());
  await Future<void>.delayed(const Duration(seconds: 4));
  try {
    await _measure();
  } on Object catch (error, trace) {
    print('MESURE erreur $error $trace');
  }
  print('MESURE fin');
  if (Platform.isMacOS) exit(0);
}

Future<void> _serve(List<Object> a) async {
  final reply = a[0] as SendPort;
  final server = await SecureServerSocket.bind(
    '127.0.0.1',
    0,
    SecurityContext()
      ..useCertificateChainBytes(utf8.encode(a[1] as String))
      ..usePrivateKeyBytes(utf8.encode(a[2] as String)),
  );
  reply.send(server.port);
  server.listen((socket) => socket.listen((_) {}, onDone: socket.destroy));
}

Future<double> _send(int port, int size) async {
  final socket = await SecureSocket.connect(
    '127.0.0.1',
    port,
    onBadCertificate: (_) => true,
  );
  final block = Uint8List(1 << 20);
  final clock = Stopwatch()..start();
  for (var i = 0; i < size; i++) {
    socket.add(block);
    await socket.flush();
  }
  final speed = size * 1.048576 / (clock.elapsedMicroseconds / 1e6);
  socket.destroy();
  return speed;
}

/// Autre appareil, avec le vrai moteur, dans un isolat à part.
class _Memory implements ReceivedFiles, ReceivedBatch, ReceivedOutput {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
  @override
  Future<ReceivedBatch> begin(
    int bytes, {
    Map<String, String> places = const {},
  }) async => this;
  @override
  Map<String, String> get places => const {};
  @override
  Future<ReceivedOutput> createFile(
    String path, {
    bool grouped = false,
  }) async => this;
  @override
  Future<void> write(Uint8List bytes) async {}
  @override
  Future<void> keep() async {}
  @override
  Future<void> close() async {}
}

Future<LocalDevice> _device(String name) async => LocalDevice(
  identity: await DeviceIdentity.generate(),
  name: name,
  platform: DevicePlatform.windows,
);

Future<PairingServer> _host(LocalDevice device) => PairingServer.start(
  device,
  onTransfer: (channel, _) async {
    final task = ReceiveTask(storage: _Memory());
    await task.run(channel, await greetSender(channel), onRequest: task.accept);
  },
);

Future<double> _engine(int port, Uint8List expected, int size) async {
  final channel = await const PairingClient().openTransfer(
    await _device('A'),
    address: '127.0.0.1',
    port: port,
    expected: expected,
  );
  final block = Uint8List(1 << 20);
  final clock = Stopwatch()..start();
  await SendTask(
    files: [
      SourceFile(
        entry: ManifestEntry.file('gros.bin', size << 20),
        open: (_) async* {
          for (var i = 0; i < size; i++) {
            yield block;
          }
        },
      ),
    ],
    newHash: Platform.isAndroid && ServicesBinding.rootIsolateToken != null
        ? AndroidHash.start
        : HashWorker.start,
  ).run(channel);
  return size * 1.048576 / (clock.elapsedMicroseconds / 1e6);
}

Future<void> _other(SendPort reply) async {
  final device = await _device('B');
  final server = await _host(device);
  reply.send((server.port, device.identity.fingerprint));
}

Future<double> _elsewhere(int port, Uint8List seen) =>
    Isolate.run(() => _engine(port, seen, 100));

Future<void> _measure() async {
  void tell(String what, double speed) =>
      print('MESURE $what : ${speed.toStringAsFixed(1)} Mo/s');

  final identity = await DeviceIdentity.generate();
  final pem = jsonDecode(identity.serialize()) as Map<String, dynamic>;
  final port = ReceivePort();
  await Isolate.spawn(_serve, [
    port.sendPort,
    pem['cert'] as String,
    pem['key'] as String,
  ]);
  final server = await port.first as int;
  for (var round = 0; round < 2; round++) {
    tell('envoi chiffré, fil de l\'écran', await _send(server, 100));
    tell('envoi chiffré, à part', await Isolate.run(() => _send(server, 200)));
    final clock = Stopwatch()..start();
    await Future.wait([
      for (var i = 0; i < 3; i++) Isolate.run(() => _send(server, 100)),
    ]);
    tell(
      'envoi chiffré, trois à part',
      300 * 1.048576 / (clock.elapsedMicroseconds / 1e6),
    );
    final answer = ReceivePort();
    await Isolate.spawn(_other, answer.sendPort);
    final (far, print1) = await answer.first as (int, Uint8List);
    tell('ENVOI COMPLET', await _engine(far, print1, 100));
    final me = await _device('C');
    final here = await _host(me);
    final (at, seen) = (here.port, me.identity.fingerprint);
    tell('RÉCEPTION COMPLÈTE', await _elsewhere(at, seen));
    await here.close();
  }

  final block = Uint8List(1 << 20);
  final hash = await (Platform.isAndroid ? AndroidHash.start() : HashWorker.start());
  var clock = Stopwatch()..start();
  for (var i = 0; i < 200; i++) {
    await hash.add(block);
  }
  await hash.finish();
  tell('contrôle SHA-256', 200 * 1.048576 / (clock.elapsedMicroseconds / 1e6));
  hash.stop();

  if (Platform.isAndroid) {
    final batch = await const MediaStoreReceivedFiles().begin(300 << 20);
    final name = 'mesure ${DateTime.now().millisecondsSinceEpoch}.bin';
    final output = await batch.createFile(name);
    clock = Stopwatch()..start();
    for (var i = 0; i < 300; i++) {
      await output.write(block);
    }
    tell(
      'écriture Android',
      300 * 1.048576 / (clock.elapsedMicroseconds / 1e6),
    );
    await output.keep();
    await batch.close();
    clock = Stopwatch()..start();
    var read = 0;
    await for (final part in readAndroidDocument(batch.places[name]!)) {
      read += part.length;
    }
    tell('lecture Android', read / 1e6 / (clock.elapsedMicroseconds / 1e6));
  }
}

class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox.square(
          dimension: 200,
          child: CircularProgressIndicator(strokeWidth: 20),
        ),
      ),
    ),
  );
}
