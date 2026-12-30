// Mesure chaque étape d'un envoi dans une vraie application, écran animé.
// flutter build <cible> --release -t tool/mesure_app.dart
// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:katchi/security/device_identity.dart';
import 'package:katchi/storage/android_files.dart';
import 'package:katchi/transfer/engine/hash_worker.dart';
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

Future<double> _receive(SecureServerSocket server, int port, int size) async {
  final done = Completer<double>();
  final clock = Stopwatch();
  server.listen((socket) {
    var got = 0;
    socket.listen((bytes) {
      if (got == 0) clock.start();
      got += bytes.length;
      if (got >= size << 20 && !done.isCompleted) {
        done.complete(got / 1e6 / (clock.elapsedMicroseconds / 1e6));
      }
    }, onError: (_) {});
  });
  unawaited(Isolate.run(() => _send(port, size)));
  return done.future;
}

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
    final here = await SecureServerSocket.bind(
      '127.0.0.1',
      0,
      identity.serverContext(),
    );
    tell(
      'réception chiffrée, fil de l\'écran',
      await _receive(here, here.port, 100),
    );
    await here.close();
  }

  final block = Uint8List(1 << 20);
  final hash = await HashWorker.start();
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
    tell('écriture Android', 300 * 1.048576 / (clock.elapsedMicroseconds / 1e6));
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
