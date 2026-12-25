import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:katchi/core/models/transfer.dart';
import 'package:katchi/network/pairing/pairing_client.dart';
import 'package:katchi/network/pairing/pairing_models.dart';
import 'package:katchi/network/pairing/pairing_server.dart';
import 'package:katchi/network/transport/message_channel.dart';
import 'package:katchi/storage/outgoing_files.dart';
import 'package:katchi/storage/received_files.dart';
import 'package:katchi/transfer/engine/receive_task.dart';
import 'package:katchi/transfer/engine/send_task.dart';
import 'package:katchi/transfer/engine/transfer_task.dart';

import '../network/fakes.dart';

/// Moteur complet : vrais fichiers, vraies connexions TLS sur la machine.
void main() {
  late Directory base;
  late Directory source;
  late Directory target;
  late LocalDevice phone;
  late LocalDevice mac;

  setUpAll(() async {
    phone = await localDevice('Téléphone');
    mac = await localDevice('Mac');
  });
  setUp(() async {
    base = await Directory.systemTemp.createTemp('katchi');
    source = await Directory('${base.path}/source').create();
    target = Directory('${base.path}/recus');
  });
  tearDown(() => base.delete(recursive: true));

  Uint8List random(int length) {
    final generator = Random(length);
    return Uint8List.fromList(
      List.generate(length, (_) => generator.nextInt(256)),
    );
  }

  Future<File> write(String path, List<int> bytes) async {
    final file = File('${source.path}/$path');
    await file.parent.create(recursive: true);
    return file.writeAsBytes(bytes);
  }

  ReceivedFiles storage() => DirectoryReceivedFiles(
    label: 'essai',
    locate: () async => target,
    open: null,
  );

  Future<List<SourceFile>> pick(List<String> names) async => mergeOutgoing(
    await const SystemOutgoingFiles().fromPaths([
      for (final name in names) '${source.path}/$name',
    ]),
  );

  /// Ouvre une session réelle et rend le résultat du côté qui reçoit.
  Future<(MessageChannel, ReceiveTask, Future<TransferStopped?>)> open({
    void Function(ReceiveTask)? onRequest,
    ReceivedFiles? files,
  }) async {
    final task = ReceiveTask(storage: files ?? storage());
    final end = Completer<TransferStopped?>();
    final server = await PairingServer.start(
      mac,
      onTransfer: (channel, peer) async {
        expect(peer.fingerprint, phone.identity.fingerprint);
        try {
          await task.run(
            channel,
            onRequest: () => (onRequest ?? (task) => task.accept())(task),
          );
          end.complete(null);
        } on TransferStopped catch (stopped) {
          end.complete(stopped);
        }
      },
    );
    addTearDown(server.close);
    final channel = await const PairingClient().openTransfer(
      phone,
      address: '127.0.0.1',
      port: server.port,
      expected: mac.identity.fingerprint,
    );
    return (channel, task, end.future);
  }

  Future<TransferStopped?> sending(
    SendTask task,
    MessageChannel channel,
  ) async {
    try {
      await task.run(channel);
      return null;
    } on TransferStopped catch (stopped) {
      return stopped;
    }
  }

  Future<List<String>> received() async =>
      !await target.exists()
            ? []
            : [
                await for (final item in target.list(recursive: true))
                  item.path.substring(target.path.length + 1),
              ]
        ..sort();

  test('fichiers, dossiers, vides et accents arrivent à l’identique', () async {
    final big = random(5 * 1024 * 1024 + 123);
    await write('Vidéo été.mp4', big);
    await write('vide.txt', const []);
    await write('Cours/a.pdf', random(1000));
    await write('Cours/sous dossier/b.bin', random(1024 * 1024));
    await Directory('${source.path}/Cours/rien').create();
    final task = SendTask(
      files: await pick(['Vidéo été.mp4', 'vide.txt', 'Cours']),
    );
    final updates = <TransferUpdate>[];
    task.updates.listen(updates.add);
    final (channel, receive, end) = await open();
    expect(await sending(task, channel), isNull);
    expect(await end, isNull);
    expect(await received(), [
      'Cours',
      'Cours/a.pdf',
      'Cours/rien',
      'Cours/sous dossier',
      'Cours/sous dossier/b.bin',
      'Vidéo été.mp4',
      'vide.txt',
    ]);
    expect(await File('${target.path}/Vidéo été.mp4').readAsBytes(), big);
    expect(
      await File('${target.path}/Cours/a.pdf').readAsBytes(),
      random(1000),
    );
    expect(receive.totalBytes, task.totalBytes);
    // La progression ne recule jamais et ne dépasse pas le total.
    final progress = updates.map((u) => u.transferredBytes).toList();
    expect(progress, [...progress]..sort());
    expect(progress.last, task.totalBytes);
    expect(updates.first.status, TransferStatus.waitingForApproval);
    expect(updates.last.status, TransferStatus.verifying);
  });

  test('rien n’est écrasé', () async {
    await target.create();
    await File('${target.path}/a.txt').writeAsString('ancien');
    await Directory('${target.path}/D').create();
    await write('a.txt', utf8.encode('nouveau'));
    await write('D/x', [1]);
    final (channel, _, end) = await open();
    final task = SendTask(files: await pick(['a.txt', 'D']));
    expect(await sending(task, channel), isNull);
    await end;
    expect(await received(), ['D', 'D (2)', 'D (2)/x', 'a (2).txt', 'a.txt']);
    expect(await File('${target.path}/a.txt').readAsString(), 'ancien');
  });

  test('un refus n’envoie et n’écrit rien', () async {
    await write('a.txt', [1, 2, 3]);
    final (channel, _, end) = await open(onRequest: (task) => task.refuse());
    final task = SendTask(files: await pick(['a.txt']));
    expect((await sending(task, channel))!.outcome, TransferOutcome.refused);
    expect((await end)!.outcome, TransferOutcome.refused);
    expect(await received(), isEmpty);
  });

  test('l’expéditeur renonce avant la réponse', () async {
    await write('a.txt', [1, 2, 3]);
    late final SendTask task;
    final (channel, _, end) = await open(onRequest: (_) => task.cancel());
    task = SendTask(files: await pick(['a.txt']));
    expect((await sending(task, channel))!.outcome, TransferOutcome.cancelled);
    expect((await end)!.outcome, TransferOutcome.cancelled);
    expect(await received(), isEmpty);
  });

  for (final bySender in [true, false]) {
    test(
      'annulé en cours par ${bySender ? 'l’expéditeur' : 'le destinataire'}',
      () async {
        await write('gros.bin', Uint8List(80 * 1024 * 1024));
        await write('petit.txt', [1]);
        final task = SendTask(files: await pick(['petit.txt', 'gros.bin']));
        final (channel, receive, end) = await open();
        final TransferTask canceller = bySender ? task : receive;
        canceller.updates
            .firstWhere((u) => u.transferredBytes > 1024 * 1024)
            .then((_) => canceller.cancel());
        final sent = await sending(task, channel);
        expect(sent!.outcome, TransferOutcome.cancelled);
        expect((await end)!.outcome, TransferOutcome.cancelled);
        // Même le petit fichier déjà complet a disparu.
        expect(await received(), isEmpty);
      },
    );
  }

  test('fichier modifié pendant l’envoi', () async {
    await write('a.bin', random(1000));
    final files = await pick(['a.bin']);
    await write('a.bin', random(900));
    final (channel, _, end) = await open();
    final stopped = await sending(SendTask(files: files), channel);
    expect(stopped!.failure, TransferFailure.sourceChanged);
    expect((await end)!.failure, TransferFailure.sourceChanged);
    expect(await received(), isEmpty);
  });

  test('fichier supprimé avant l’envoi', () async {
    await write('a.bin', random(1000));
    final files = await pick(['a.bin']);
    await File('${source.path}/a.bin').delete();
    final (channel, _, end) = await open();
    final stopped = await sending(SendTask(files: files), channel);
    expect(stopped!.failure, TransferFailure.accessDenied);
    await end;
    expect(await received(), isEmpty);
  });

  test('disque plein annoncé aux deux personnes', () async {
    await write('a.bin', random(1000));
    final (channel, _, end) = await open(files: _FullStorage());
    final stopped = await sending(
      SendTask(files: await pick(['a.bin'])),
      channel,
    );
    expect(stopped!.failure, TransferFailure.notEnoughSpace);
    expect((await end)!.failure, TransferFailure.notEnoughSpace);
  });

  test('les restes d’un arrêt brutal sont effacés', () async {
    await Directory('${target.path}/.katchi-1.partiel').create(recursive: true);
    await write('a.txt', [1]);
    final (channel, _, end) = await open();
    await sending(SendTask(files: await pick(['a.txt'])), channel);
    await end;
    expect(await received(), ['a.txt']);
  });

  group('expéditeur malveillant', () {
    /// Suit le protocole à la main jusqu'à l'accord.
    Future<(MessageChannel, Future<TransferStopped?>, Object?)> attack(
      List<List<Object>> list, {
      int? bytes,
    }) async {
      final (channel, _, end) = await open();
      expect((await channel.receive())['t'], 'ready');
      final total = list.fold(0, (sum, e) => sum + max(0, e[1] as int));
      channel
        ..send({'t': 'offer', 'count': list.length, 'bytes': bytes ?? total})
        ..send({'t': 'files', 'list': list})
        ..send({'t': 'offer-end'});
      final answer = await channel.receive();
      return (channel, end, answer['t'] == 'accept' ? answer['token'] : null);
    }

    Future<TransferStopped> finish(
      MessageChannel channel,
      Future<TransferStopped?> end,
    ) async {
      final stopped = (await end.timeout(const Duration(seconds: 20)))!;
      await channel.close();
      expect(await received(), isEmpty);
      return stopped;
    }

    test('chemin qui sort du dossier', () async {
      final (channel, end, token) = await attack([
        ['../../pirate', 3],
      ]);
      expect(token, isNull);
      final stopped = await finish(channel, end);
      expect(stopped.failure, TransferFailure.invalidRequest);
      expect(await File('${base.path}/pirate').exists(), isFalse);
    });

    test('total mensonger', () async {
      final (channel, end, token) = await attack([
        ['a', 3],
      ], bytes: 1);
      expect(token, isNull);
      await finish(channel, end);
    });

    test('jeton faux', () async {
      final (channel, end, token) = await attack([
        ['a', 3],
      ]);
      expect(token, isNotNull);
      channel.send({'t': 'start', 'token': base64.encode(Uint8List(32))});
      await finish(channel, end);
    });

    test('contenu qui ne correspond pas à son empreinte', () async {
      final (channel, end, token) = await attack([
        ['a', 3],
      ]);
      channel
        ..send({'t': 'start', 'token': token})
        ..send({'t': 'file', 'i': 0});
      await channel.sendData([1, 2, 3]);
      channel.send({
        't': 'end',
        'i': 0,
        'sha256': base64.encode(sha256.convert([1, 2, 4]).bytes),
      });
      final stopped = await finish(channel, end);
      expect(stopped.failure, TransferFailure.integrity);
    });

    test('plus de données qu’annoncé', () async {
      final (channel, end, token) = await attack([
        ['a', 3],
      ]);
      channel
        ..send({'t': 'start', 'token': token})
        ..send({'t': 'file', 'i': 0});
      await channel.sendData([1, 2, 3, 4]);
      await finish(channel, end);
    });

    test('coupure nette au milieu d’un fichier', () async {
      final (channel, end, token) = await attack([
        ['a', 3000],
      ]);
      channel
        ..send({'t': 'start', 'token': token})
        ..send({'t': 'file', 'i': 0});
      await channel.sendData(random(100));
      await channel.close();
      final stopped = await finish(channel, end);
      expect(stopped.failure, TransferFailure.connectionLost);
      expect(await received(), isEmpty);
    });
  });

  test('des données avant authentification sont refusées', () async {
    final server = await PairingServer.start(mac);
    addTearDown(server.close);
    final socket = await SecureSocket.connect(
      '127.0.0.1',
      server.port,
      onBadCertificate: (_) => true,
    );
    final channel = MessageChannel(socket);
    await channel.receive();
    await channel.sendData([1, 2, 3]);
    await expectLater(channel.receive(), throwsA(isA<ChannelException>()));
    await channel.close();
  });
}

class _FullStorage implements ReceivedFiles {
  @override
  Future<ReceivedBatch> begin(int expectedBytes) async =>
      throw const StorageFull();
  @override
  bool get canReveal => false;
  @override
  String get label => '';
  @override
  Future<void> reveal() async {}
}
