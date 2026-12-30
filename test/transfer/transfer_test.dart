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
import 'package:katchi/transfer/protocol/manifest.dart';

import '../network/fakes.dart';
import 'relay.dart';

const _patience = Duration(seconds: 10);

/// Moteur complet : vrais fichiers, vraies connexions TLS sur la machine.
void main() {
  late Directory base;
  late Directory source;
  late Directory target;
  late LocalDevice phone;
  late LocalDevice mac;
  late Relay relay;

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
    openFolder: null,
  );

  Future<List<SourceFile>> pick(List<String> names) async => mergeOutgoing(
    await const SystemOutgoingFiles().fromPaths([
      for (final name in names) '${source.path}/$name',
    ]),
  );

  Future<MessageChannel> connect() => const PairingClient().openTransfer(
    phone,
    address: '127.0.0.1',
    port: relay.port,
    expected: mac.identity.fingerprint,
  );

  /// Ouvre une session réelle et rend le résultat du côté qui reçoit.
  Future<(MessageChannel, ReceiveTask, Future<TransferStopped?>)> open({
    void Function(ReceiveTask)? onRequest,
    ReceivedFiles? files,
    bool resumable = false,
    KeptPart? previous,
  }) async {
    final task = ReceiveTask(storage: files ?? storage(), previous: previous);
    final end = Completer<TransferStopped?>();
    final server = await PairingServer.start(
      mac,
      onTransfer: (channel, peer) async {
        expect(peer.fingerprint, phone.identity.fingerprint);
        try {
          final first = await greetSender(channel);
          if (first['t'] == 'resume') {
            expect(task.opens(first['token']), isTrue);
            task.resumeOn(channel);
            return await channel.closed;
          }
          await task.run(
            channel,
            first,
            onRequest: () => (onRequest ?? (task) => task.accept())(task),
            resumable: resumable,
          );
          end.complete(null);
        } on TransferStopped catch (stopped) {
          end.complete(stopped);
        }
      },
    );
    addTearDown(server.close);
    relay = await Relay.start(server.port);
    addTearDown(relay.close);
    return (await connect(), task, end.future);
  }

  Future<TransferStopped?> sending(
    SendTask task,
    MessageChannel channel, {
    bool resumable = false,
  }) async {
    try {
      await task.run(channel, reconnect: resumable ? connect : null);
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
        // Le petit fichier, complet, reste. L'autre ne laisse aucune trace.
        expect(await received(), ['petit.txt']);
        expect(receive.kept, 1);
        expect(task.kept, bySender ? lessThanOrEqualTo(1) : 1);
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

  group('nouvel essai après un arrêt', () {
    const mib = 1024 * 1024;

    /// Arrête l'envoi dès que [bytes] octets sont arrivés.
    Future<KeptPart> stopAt(List<String> names, int bytes) async {
      final task = SendTask(files: await pick(names));
      final (channel, receive, end) = await open();
      receive.updates
          .firstWhere((u) => u.transferredBytes >= bytes)
          .then((_) => receive.cancel());
      await sending(task, channel);
      await end;
      expect(task.token, receive.token);
      return receive.part!;
    }

    test('un dossier se complète, sans doublon ni renvoi', () async {
      await write('Photos/1.jpg', random(1000));
      await write('Photos/2.jpg', random(2000));
      await write('Photos/3.jpg', Uint8List(80 * mib));
      // L'ordre du disque varie : le gros fichier passe toujours en dernier.
      final files = await pick(['Photos'])
        ..sort((a, b) => a.entry.path.compareTo(b.entry.path));
      final first = SendTask(files: files);
      final (channel, receive, end) = await open();
      receive.updates
          .firstWhere((u) => u.transferredBytes > mib)
          .then((_) => receive.cancel());
      await sending(first, channel);
      await end;
      expect(await received(), ['Photos', 'Photos/1.jpg', 'Photos/2.jpg']);
      expect(keptByItem(receive.entries, receive.kept).single, (
        files: 2,
        complete: false,
      ));

      final second = SendTask(files: files, again: first.token);
      final progress = <int>[];
      second.updates.listen((u) => progress.add(u.transferredBytes));
      final (next, again, done) = await open(previous: receive.part);
      expect(await sending(second, next), isNull);
      expect(await done, isNull);
      expect(again.alreadyKept, 2);
      expect(progress.where((bytes) => bytes > 0).first, 3000);
      expect(await received(), [
        'Photos',
        'Photos/1.jpg',
        'Photos/2.jpg',
        'Photos/3.jpg',
      ]);
      expect(relay.forwarded, lessThan(82 * mib));
    });

    test('un fichier reçu puis effacé repart', () async {
      await write('a.bin', random(1000));
      await write('b.bin', Uint8List(80 * mib));
      final part = await stopAt(['a.bin', 'b.bin'], mib);
      await File('${target.path}/a.bin').delete();
      final task = SendTask(
        files: await pick(['a.bin', 'b.bin']),
        again: part.token,
      );
      final (channel, receive, end) = await open(previous: part);
      expect(await sending(task, channel), isNull);
      await end;
      expect(receive.alreadyKept, 0);
      expect(await received(), ['a.bin', 'b.bin']);
    });

    test('un fichier modifié entre-temps repart en entier', () async {
      await write('a.bin', random(1000));
      await write('b.bin', Uint8List(80 * mib));
      final part = await stopAt(['a.bin', 'b.bin'], mib);
      await write('a.bin', random(1500));
      final task = SendTask(
        files: await pick(['a.bin', 'b.bin']),
        again: part.token,
      );
      final (channel, _, end) = await open(previous: part);
      expect(await sending(task, channel), isNull);
      await end;
      expect(await received(), ['a (2).bin', 'a.bin', 'b.bin']);
    });

    test('un faux rappel ne fait rien sauter', () async {
      await write('a.bin', random(1000));
      await write('b.bin', Uint8List(80 * mib));
      final part = await stopAt(['a.bin', 'b.bin'], mib);
      final task = SendTask(
        files: await pick(['a.bin', 'b.bin']),
        again: base64.encode(Uint8List(32)),
      );
      final (channel, receive, end) = await open(previous: part);
      expect(await sending(task, channel), isNull);
      await end;
      expect(receive.alreadyKept, 0);
      expect(await received(), ['a (2).bin', 'a.bin', 'b.bin']);
    });

    test('une application incomplète ne laisse rien', () async {
      await write('Jeu/base.apk', random(1000));
      await write('Jeu/split.apk', Uint8List(80 * mib));
      await write('note.txt', [1]);
      final files = [
        ...await pick(['note.txt']),
        ...(await pick(['Jeu'])
          ..sort((a, b) => a.entry.path.compareTo(b.entry.path))),
      ];
      final task = SendTask(files: files);
      final (channel, receive, end) = await open();
      receive.updates
          .firstWhere((u) => u.transferredBytes > mib)
          .then((_) => receive.cancel());
      await sending(task, channel);
      await end;
      expect(await received(), ['note.txt']);
      expect(receive.kept, 1);

      final (next, again, done) = await open(previous: receive.part);
      expect(
        await sending(SendTask(files: files, again: task.token), next),
        isNull,
      );
      await done;
      expect(again.alreadyKept, 1);
      expect(await received(), [
        'Jeu',
        'Jeu/base.apk',
        'Jeu/split.apk',
        'note.txt',
      ]);
    });
  });

  group('reprise', () {
    /// Coupe la connexion chaque fois que [task] atteint un de ces seuils.
    void cutAt(TransferTask task, List<int> thresholds) {
      final left = [...thresholds];
      task.updates.listen((update) {
        if (left.isNotEmpty && update.transferredBytes >= left.first) {
          left.removeAt(0);
          relay.cut();
        }
      });
    }

    test('plusieurs coupures, contenu identique', () async {
      const mib = 1024 * 1024;
      await write('a.bin', random(3 * mib));
      final big = Uint8List(60 * mib);
      for (var i = 0; i < big.length; i += 4096) {
        big[i] = i >> 12;
      }
      await write('gros.bin', big);
      await write('fin.txt', [1, 2]);
      final task = SendTask(
        files: await pick(['a.bin', 'gros.bin', 'fin.txt']),
      );
      final (channel, receive, end) = await open(resumable: true);
      final seen = <TransferStatus>{};
      final progress = <int>[];
      task.updates.listen((update) {
        seen.add(update.status);
        progress.add(update.transferredBytes);
      });
      cutAt(receive, [2 * mib, 12 * mib, 30 * mib]);
      expect(await sending(task, channel, resumable: true), isNull);
      expect(await end, isNull);
      expect(relay.cuts, 3);
      expect(seen, contains(TransferStatus.interrupted));
      expect(progress, [...progress]..sort(), reason: 'rien n’est renvoyé');
      expect(await received(), ['a.bin', 'fin.txt', 'gros.bin']);
      final copy = await File('${target.path}/gros.bin').readAsBytes();
      expect(sha256.convert(copy), sha256.convert(big));
      // La suite seulement est repartie, avec au plus quelques blocs en vol.
      expect(relay.forwarded, lessThan(63 * mib + 3 * 24 * mib));
    });

    test('début du fichier modifié pendant la coupure', () async {
      await write('a.bin', Uint8List(40 * 1024 * 1024));
      final task = SendTask(files: await pick(['a.bin']));
      final (channel, receive, end) = await open(resumable: true);
      receive.updates
          .firstWhere((u) => u.transferredBytes > 5 * 1024 * 1024)
          .then((_) async {
            final file = await File('${source.path}/a.bin')
                .open(mode: FileMode.append);
            await file.setPosition(0);
            await file.writeByte(9);
            await file.close();
            relay.cut();
          });
      final stopped = await sending(task, channel, resumable: true);
      expect(stopped!.failure, TransferFailure.integrity);
      await end;
      expect(await received(), isEmpty);
    });

    test('coupure pendant l’enregistrement final', () async {
      await write('a.bin', random(1000));
      final slow = _SlowStorage(storage());
      final task = SendTask(files: await pick(['a.bin']));
      final (channel, _, end) = await open(resumable: true, files: slow);
      unawaited(
        slow.committing.future.then((_) async {
          relay.cut();
          await Future<void>.delayed(const Duration(seconds: 3));
          slow.finish.complete();
        }),
      );
      // Réussite annoncée des deux côtés, sans deuxième exemplaire.
      expect(await sending(task, channel, resumable: true), isNull);
      expect(await end, isNull);
      expect(await received(), ['a.bin']);
    });

    test('annulé pendant la coupure par le destinataire', () async {
      await write('a.bin', Uint8List(40 * 1024 * 1024));
      final task = SendTask(files: await pick(['a.bin']));
      final (channel, receive, end) = await open(resumable: true);
      cutAt(receive, [1024 * 1024]);
      receive.updates
          .firstWhere((u) => u.status == TransferStatus.interrupted)
          .then((_) => receive.cancel());
      final stopped = await sending(task, channel, resumable: true);
      expect(stopped!.outcome, TransferOutcome.cancelled);
      expect((await end)!.outcome, TransferOutcome.cancelled);
      expect(await received(), isEmpty);
    });

    test('annulé pendant la coupure par l’expéditeur', () async {
      await write('a.bin', Uint8List(40 * 1024 * 1024));
      final task = SendTask(files: await pick(['a.bin']));
      final (channel, receive, end) = await open(resumable: true);
      cutAt(receive, [1024 * 1024]);
      task.updates
          .firstWhere((u) => u.status == TransferStatus.interrupted)
          .then((_) {
            relay.blocked = true;
            task.cancel();
          });
      final stopped = await sending(task, channel, resumable: true);
      expect(stopped!.outcome, TransferOutcome.cancelled);
      receive.cancel();
      await end;
      expect(await received(), isEmpty);
    });
  });

  for (final bySender in [true, false]) {
    test('pause demandée par ${bySender ? 'l’expéditeur' : 'le destinataire'}, '
        'puis reprise par l’autre', () async {
      await write('a.bin', Uint8List(80 * 1024 * 1024));
      final task = SendTask(files: await pick(['a.bin']));
      final (channel, receive, end) = await open();
      final TransferTask first = bySender ? task : receive;
      final TransferTask second = bySender ? receive : task;
      final last = {task: 0, receive: 0};
      for (final side in [task, receive]) {
        side.updates.listen((u) => last[side] = u.transferredBytes);
      }
      final bothPaused = Future.wait([
        for (final side in [task, receive])
          side.updates.firstWhere((u) => u.status == TransferStatus.paused),
      ]);
      receive.updates
          .firstWhere((u) => u.transferredBytes > 1024 * 1024)
          .then((_) => first.pause());
      final sent = sending(task, channel);
      await bothPaused;
      // Laisser arriver ce qui était en route, puis plus rien ne bouge.
      await Future<void>.delayed(const Duration(seconds: 1));
      final before = last[receive]!;
      expect(before, lessThan(80 * 1024 * 1024));
      await Future<void>.delayed(const Duration(seconds: 1));
      expect(last[receive], before);
      second.resume();
      expect(await sent, isNull);
      expect(await end, isNull);
      expect(await received(), ['a.bin']);
    });
  }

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
        ..send({'t': 'file', 'i': 0, 'from': 0});
      await channel.sendData(Uint8List.fromList([1, 2, 3]), timeout: _patience);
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
        ..send({'t': 'file', 'i': 0, 'from': 0});
      await channel.sendData(
        Uint8List.fromList([1, 2, 3, 4]),
        timeout: _patience,
      );
      await finish(channel, end);
    });

    test('coupure nette au milieu d’un fichier', () async {
      final (channel, end, token) = await attack([
        ['a', 3000],
      ]);
      channel
        ..send({'t': 'start', 'token': token})
        ..send({'t': 'file', 'i': 0, 'from': 0});
      await channel.sendData(random(100), timeout: _patience);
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
    await channel.sendData(Uint8List.fromList([1, 2, 3]), timeout: _patience);
    await expectLater(channel.receive(), throwsA(isA<ChannelException>()));
    await channel.close();
  });
}

/// Ce que ces essais n'utilisent pas.
abstract class _OnlyBegin implements ReceivedFiles {
  @override
  bool get canReveal => false;
  @override
  String get label => '';
  @override
  Future<void> reveal() async {}
  @override
  Future<bool> exists(String place) async => false;
  @override
  Future<void> open(String place) async {}
  @override
  Future<String?> source(String place) async => null;
}

class _FullStorage extends _OnlyBegin {
  @override
  Future<ReceivedBatch> begin(
    int expectedBytes, {
    Map<String, String> places = const {},
  }) async => throw const StorageFull();
}

/// Retient l'enregistrement du fichier jusqu'à [finish].
class _SlowStorage extends _OnlyBegin {
  _SlowStorage(this._real);

  final ReceivedFiles _real;
  final committing = Completer<void>();
  final finish = Completer<void>();

  @override
  Future<ReceivedBatch> begin(
    int expectedBytes, {
    Map<String, String> places = const {},
  }) async => _SlowBatch(this, await _real.begin(expectedBytes));
}

class _SlowBatch implements ReceivedBatch {
  _SlowBatch(this._storage, this._real);

  final _SlowStorage _storage;
  final ReceivedBatch _real;

  @override
  Map<String, String> get places => _real.places;
  @override
  Future<ReceivedOutput> createFile(
    String path, {
    bool grouped = false,
  }) async =>
      _SlowOutput(_storage, await _real.createFile(path, grouped: grouped));
  @override
  Future<void> createFolder(String path) => _real.createFolder(path);
  @override
  Future<void> keepGroup(String root) => _real.keepGroup(root);
  @override
  Future<void> close() => _real.close();
}

class _SlowOutput implements ReceivedOutput {
  _SlowOutput(this._storage, this._real);

  final _SlowStorage _storage;
  final ReceivedOutput _real;

  @override
  Future<void> write(Uint8List bytes) => _real.write(bytes);
  @override
  Future<void> close() => _real.close();
  @override
  Future<void> keep() async {
    _storage.committing.complete();
    await _storage.finish.future;
    await _real.keep();
  }
}
