// Mesure chaque étape d'un envoi dans une vraie application, écran animé.
// flutter build <cible> --release -t tool/mesure_app.dart
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:katchi/core/models/device.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/security/device_identity.dart';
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
    newHash:
        Platform.isAndroid &&
            ServicesBinding.rootIsolateToken != null &&
            !const bool.fromEnvironment('DART')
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

  for (var round = 0; round < 3; round++) {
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
