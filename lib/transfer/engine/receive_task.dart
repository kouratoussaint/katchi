import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/models/transfer.dart';
import '../../network/transport/message_channel.dart';
import '../../security/handshake.dart';
import '../../storage/received_files.dart';
import '../protocol/manifest.dart';
import 'hash_worker.dart';
import 'transfer_task.dart';

/// Reçoit des fichiers d'un appareil déjà authentifié et associé.
class ReceiveTask extends TransferTask {
  ReceiveTask({required this.storage});

  final ReceivedFiles storage;

  late final List<ManifestEntry> entries;
  late final int totalBytes;
  final _decision = Completer<bool>();

  static const _progressEvery = Duration(milliseconds: 200);
  static const _silentTicks = 25;

  void accept() => _decide(true);
  void refuse() => _decide(false);

  void _decide(bool accepted) {
    if (!_decision.isCompleted) _decision.complete(accepted);
  }

  /// [onRequest] est appelé quand la proposition est complète et contrôlée,
  /// [onAccepted] quand la personne l'a acceptée.
  /// Se termine quand tout est vérifié et enregistré.
  Future<void> run(
    MessageChannel channel, {
    required void Function() onRequest,
    void Function()? onAccepted,
  }) => runWith(channel, () async {
    channel.send({'t': 'ready'});
    await _readOffer(channel);
    onRequest();

    // Le prochain message est « start », ou un abandon de l'expéditeur.
    final next = channel.receive(
      timeout: approvalTimeout + const Duration(seconds: 30),
    );
    final first = await guard(
      Future.any<Object>([
        _decision.future.timeout(approvalTimeout, onTimeout: () => false),
        next,
      ]),
    );
    if (first is Map<String, Object?>) {
      checkEnd(first);
      throw const ChannelException('message inattendu');
    }
    if (first == false) throw const TransferStopped(TransferOutcome.refused);
    onAccepted?.call();

    final batch = await storage.begin(totalBytes);
    try {
      final token = base64.encode(secureRandomBytes(32));
      channel.send({'t': 'accept', 'token': token});
      final start = await guard(next);
      checkEnd(start);
      if (start['t'] != 'start' ||
          !constantTimeEquals(
            utf8.encode('${start['token']}'),
            utf8.encode(token),
          )) {
        throw const ChannelException('jeton');
      }
      await _receiveAll(channel, batch);
    } on Object {
      await batch.discard();
      rethrow;
    }
  });

  Future<void> _readOffer(MessageChannel channel) async {
    Future<Map<String, Object?>> next() async {
      final message = await guard(channel.receive());
      checkEnd(message);
      return message;
    }

    final offer = await next();
    if (offer['t'] != 'offer') throw const ChannelException('proposition');
    final raw = <ManifestEntry>[];
    while (true) {
      final message = await next();
      if (message['t'] == 'offer-end') break;
      final list = message['list'];
      if (message['t'] != 'files' || list is! List) {
        throw const ChannelException('liste');
      }
      for (final item in list) {
        if (item case [final String path, final int size] when size >= -1) {
          raw.add(
            size < 0
                ? ManifestEntry.emptyFolder(path)
                : ManifestEntry.file(path, size),
          );
        } else {
          throw const ChannelException('entrée');
        }
      }
      if (raw.length > maxManifestEntries) {
        throw const ChannelException('trop d’entrées');
      }
    }
    entries = sanitizeManifest(raw);
    totalBytes = entries.fold(0, (sum, e) => sum + (e.isFolder ? 0 : e.size));
    if (offer['count'] != entries.length || offer['bytes'] != totalBytes) {
      throw const ChannelException('totaux');
    }
  }

  Future<void> _receiveAll(MessageChannel channel, ReceivedBatch batch) async {
    var done = 0;
    var index = 0;
    var written = 0;
    var reported = -1;
    var silence = 0;

    // Rapport régulier, même sans nouveauté : l'expéditeur sait alors que cet
    // appareil travaille encore, par exemple pendant l'enregistrement final.
    void report() {
      if (done == reported && ++silence < _silentTicks) return;
      silence = 0;
      reported = done;
      channel.send({'t': 'progress', 'bytes': done});
      publish(
        TransferUpdate(
          status: done == totalBytes && index == entries.length - 1
              ? TransferStatus.verifying
              : TransferStatus.running,
          transferredBytes: done,
          fileIndex: index,
          fileBytes: written,
        ),
      );
    }

    Future<Frame> next() async {
      while (true) {
        final frame = await guard(
          channel.receiveFrame(timeout: transferIdleTimeout),
        );
        if (frame is! JsonFrame) return frame;
        checkEnd(frame.message);
        if (frame.message['t'] != 'wait') return frame;
      }
    }

    Future<Map<String, Object?>> nextMessage(String type) async {
      final frame = await next();
      if (frame is! JsonFrame || frame.message['t'] != type) {
        throw const ChannelException('ordre');
      }
      return frame.message;
    }

    final hash = await HashWorker.start();
    report();
    final timer = Timer.periodic(_progressEvery, (_) => report());
    try {
      for (final entry in entries) {
        written = 0;
        if (entry.isFolder) {
          await batch.createFolder(entry.path);
        } else {
          if ((await nextMessage('file'))['i'] != index) {
            throw const ChannelException('numéro');
          }
          final output = await batch.createFile(entry.path);
          try {
            while (written < entry.size) {
              final frame = await next();
              if (frame is! DataFrame ||
                  frame.bytes.isEmpty ||
                  written + frame.bytes.length > entry.size) {
                throw const ChannelException('taille');
              }
              await guard(hash.add(frame.bytes));
              await output.write(frame.bytes);
              written += frame.bytes.length;
              done += frame.bytes.length;
            }
          } finally {
            await output.close();
          }
          final end = await nextMessage('end');
          final expected = base64.decode('${end['sha256']}');
          if (!constantTimeEquals(expected, await guard(hash.finish()))) {
            throw const TransferStopped.failed(TransferFailure.integrity);
          }
        }
        if (index < entries.length - 1) index++;
      }
      await nextMessage('done');
      await batch.commit();
      channel.send({'t': 'received'});
    } finally {
      timer.cancel();
      hash.stop();
    }
  }

  @override
  TransferStopped translate(Object error) => switch (error) {
    InvalidManifest() => const TransferStopped.failed(
      TransferFailure.invalidRequest,
    ),
    StorageFull() => const TransferStopped.failed(
      TransferFailure.notEnoughSpace,
    ),
    FileSystemException(:final osError?) when isDiskFull(osError.errorCode) =>
      const TransferStopped.failed(TransferFailure.notEnoughSpace),
    FileSystemException() || StorageDenied() => const TransferStopped.failed(
      TransferFailure.accessDenied,
    ),
    _ => super.translate(error),
  };
}

/// Disque plein : 28 sur les systèmes Unix ; 39 et 112 sur Windows.
bool isDiskFull(int code) =>
    Platform.isWindows ? code == 39 || code == 112 : code == 28;
