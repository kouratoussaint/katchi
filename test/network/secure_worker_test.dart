import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/network/transport/message_channel.dart';
import 'package:katchi/network/transport/secure_worker.dart';
import 'package:katchi/security/device_identity.dart';
import 'package:katchi/transfer/engine/hash_worker.dart';

const _patience = Duration(seconds: 5);

void main() {
  late SecureListener listener;
  late DeviceIdentity identity;
  late Future<MessageChannel> accepted;

  setUp(() async {
    identity = await DeviceIdentity.generate();
    listener = await SecureListener.bind(
      identity,
      address: InternetAddress.loopbackIPv4,
      ports: const [],
    );
    final channels = <MessageChannel>[];
    listener.listen(channels.add).ignore();
    accepted = Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return channels.isEmpty;
    }).then((_) => channels.first);
    accepted.ignore();
    addTearDown(listener.close);
  });

  Future<MessageChannel> connect({List<int>? expected}) async =>
      (await connectSecurely(
        '127.0.0.1',
        listener.port,
        expected: expected,
        timeout: _patience,
      )).channel;

  test('refuse un autre certificat que celui attendu', () async {
    await expectLater(
      connect(expected: List.filled(32, 1)),
      throwsA(isA<WrongCertificate>()),
    );
    final channel = await connect(expected: identity.fingerprint);
    await channel.close();
  });

  test('un port déjà pris laisse la place au suivant', () async {
    final second = await SecureListener.bind(
      identity,
      address: InternetAddress.loopbackIPv4,
      ports: [listener.port],
    );
    addTearDown(second.close);
    expect(second.port, isNot(listener.port));
  });

  test('messages et blocs arrivent entiers et dans l’ordre', () async {
    final near = await connect();
    final far = await accepted;
    near.trustPeer();
    far.trustPeer();
    final sizes = [1, 70000, 1 << 20, 3, 4 << 20, 12345];
    final sending = () async {
      for (final (i, size) in sizes.indexed) {
        near.send({'n': i});
        await near.sendData(
          Uint8List(size)..fillRange(0, size, i + 1),
          timeout: _patience,
        );
      }
    }();
    for (final (i, size) in sizes.indexed) {
      expect(await far.receive(timeout: _patience), {'n': i});
      final frame = await far.receiveFrame(timeout: _patience) as DataFrame;
      expect(frame.bytes.length, size);
      expect(frame.bytes.every((byte) => byte == i + 1), isTrue);
    }
    await sending;
    await Future.wait([near.close(), far.close()]);
  });

  test('l’envoi attend un destinataire lent, sans tout garder', () async {
    final near = await connect();
    final far = await accepted;
    near.trustPeer();
    far.trustPeer();
    var sent = 0;
    final sending = () async {
      for (; sent < 60; sent++) {
        await near.sendData(Uint8List(1 << 20), timeout: _patience);
      }
    }();
    await Future<void>.delayed(const Duration(seconds: 1));
    // Quelques blocs d'avance de chaque côté, et ceux du système.
    expect(sent, lessThan(30));
    for (var i = 0; i < 60; i++) {
      await far.receiveFrame(timeout: _patience);
    }
    await sending;
    await Future.wait([near.close(), far.close()]);
  });

  test('le dernier message passe même si l’autre écrivait encore', () async {
    final near = await connect();
    final far = await accepted;
    near.trustPeer();
    far.trustPeer();
    final sending = () async {
      while (true) {
        await near.sendData(Uint8List(1 << 20), timeout: _patience);
      }
    }();
    sending.ignore();
    await far.receiveFrame(timeout: _patience);
    far.send({'t': 'cancel'});
    final closing = far.close();
    expect(await near.receive(timeout: _patience), {'t': 'cancel'});
    await closing;
    await expectLater(sending, throwsA(isA<ConnectionLost>()));
    await near.close();
  });

  test('empreintes à la suite, et arrêt sans avoir fini', () async {
    final hash = await HashWorker.start();
    final block = Uint8List.fromList(List.generate(300000, (i) => i & 0xFF));
    await hash.add(block);
    expect(await hash.finish(), sha256.convert(block).bytes);
    expect(await hash.finish(), sha256.convert(const []).bytes);
    await hash.add(block);
    hash.stop();
  });
}
