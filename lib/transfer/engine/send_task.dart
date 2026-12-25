import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/models/transfer.dart';
import '../../network/transport/message_channel.dart';
import '../../storage/received_files.dart';
import '../protocol/manifest.dart';
import 'hash_worker.dart';
import 'transfer_task.dart';

/// Contenu à envoyer, lu en flux.
class SourceFile {
  const SourceFile({required this.entry, required this.open});

  final ManifestEntry entry;
  final Stream<List<int>> Function() open;
}

/// Envoie des fichiers à un appareil déjà authentifié.
class SendTask extends TransferTask {
  SendTask({required this.files, this.blockSize = 1024 * 1024})
    : assert(blockSize <= MessageChannel.maxData),
      totalBytes = files.fold(
        0,
        (sum, file) => sum + (file.entry.isFolder ? 0 : file.entry.size),
      );

  final List<SourceFile> files;

  /// Taille des trames de données.
  final int blockSize;
  final int totalBytes;

  int _confirmed = 0;
  int _index = 0;
  int _indexStart = 0;
  DateTime _lastSent = DateTime.now();
  bool _allSent = false;
  final _received = Completer<void>();

  static const _keepAliveEvery = Duration(seconds: 10);

  /// Se termine quand le destinataire a tout vérifié et enregistré.
  Future<void> run(MessageChannel channel) => runWith(channel, () async {
    unawaited(_received.future.then((_) {}, onError: (_) {}));
    checkEnd(await guard(channel.receive()));
    _sendOffer(channel);
    publish(const TransferUpdate(status: TransferStatus.waitingForApproval));
    final answer = await guard(
      channel.receive(timeout: approvalTimeout + const Duration(seconds: 10)),
    );
    checkEnd(answer);
    if (answer['t'] != 'accept') throw const ChannelException('réponse');
    channel.send({'t': 'start', 'token': answer['token']});

    _publish();
    unawaited(_listen(channel));
    final alive = Timer.periodic(_keepAliveEvery, (_) {
      // Source lente, par exemple un document en ligne : dire que l'on est là.
      if (DateTime.now().difference(_lastSent) >= _keepAliveEvery) {
        channel.send({'t': 'wait'});
      }
    });
    final hash = await HashWorker.start();
    try {
      for (final (index, file) in files.indexed) {
        if (!file.entry.isFolder) await _sendFile(channel, hash, index, file);
      }
    } finally {
      alive.cancel();
      hash.stop();
    }
    _allSent = true;
    channel.send({'t': 'done'});
    publish(
      TransferUpdate(
        status: TransferStatus.verifying,
        transferredBytes: totalBytes,
        fileIndex: files.length - 1,
      ),
    );
    await guard(_received.future);
  });

  void _sendOffer(MessageChannel channel) {
    channel.send({'t': 'offer', 'count': files.length, 'bytes': totalBytes});
    var page = <List<Object>>[];
    var length = 0;
    void flush() {
      if (page.isEmpty) return;
      channel.send({'t': 'files', 'list': page});
      page = [];
      length = 0;
    }

    for (final SourceFile(:entry) in files) {
      final size = utf8.encode(jsonEncode(entry.path)).length + 32;
      if (length + size > channel.maxJson - 256) flush();
      page.add([entry.path, entry.size]);
      length += size;
    }
    flush();
    channel.send({'t': 'offer-end'});
  }

  Future<void> _sendFile(
    MessageChannel channel,
    HashWorker hash,
    int index,
    SourceFile file,
  ) async {
    channel.send({'t': 'file', 'i': index});
    final size = file.entry.size;
    var sent = 0;
    try {
      final blocks = StreamIterator(_blocks(file.open(), blockSize));
      try {
        while (await guard(blocks.moveNext())) {
          final block = blocks.current;
          sent += block.length;
          if (sent > size) {
            throw const TransferStopped.failed(TransferFailure.sourceChanged);
          }
          await guard(hash.add(block));
          await guard(channel.sendData(block).timeout(transferIdleTimeout));
          _lastSent = DateTime.now();
        }
      } finally {
        await blocks.cancel();
      }
    } on Object catch (error) {
      if (error is! FileSystemException && error is! StorageDenied) rethrow;
      throw const TransferStopped.failed(TransferFailure.accessDenied);
    }
    if (sent != size) {
      throw const TransferStopped.failed(TransferFailure.sourceChanged);
    }
    channel.send({
      't': 'end',
      'i': index,
      'sha256': base64.encode(await guard(hash.finish())),
    });
  }

  /// Regroupe les petits morceaux d'un flux en blocs réguliers.
  static Stream<Uint8List> _blocks(Stream<List<int>> source, int size) async* {
    final buffer = BytesBuilder(copy: false);
    await for (final piece in source) {
      buffer.add(piece);
      if (buffer.length < size) continue;
      final all = buffer.takeBytes();
      var start = 0;
      for (; all.length - start >= size; start += size) {
        yield Uint8List.sublistView(all, start, start + size);
      }
      if (start < all.length) buffer.add(Uint8List.sublistView(all, start));
    }
    if (buffer.isNotEmpty) yield buffer.takeBytes();
  }

  /// La progression affichée est celle que confirme le destinataire.
  void _publish() {
    int size() => files[_index].entry.isFolder ? 0 : files[_index].entry.size;
    while (_index < files.length - 1 && _confirmed >= _indexStart + size()) {
      _indexStart += size();
      _index++;
    }
    publish(
      TransferUpdate(
        status: TransferStatus.running,
        transferredBytes: _confirmed,
        fileIndex: _index,
        fileBytes: _confirmed - _indexStart,
      ),
    );
  }

  Future<void> _listen(MessageChannel channel) async {
    try {
      while (true) {
        final message = await channel.receive(timeout: transferIdleTimeout);
        checkEnd(message);
        switch (message['t']) {
          case 'progress':
            final bytes = message['bytes'];
            if (bytes is int && bytes >= _confirmed && bytes <= totalBytes) {
              _confirmed = bytes;
              if (!_allSent) _publish();
            }
          case 'received':
            if (!_received.isCompleted) _received.complete();
            return;
        }
      }
    } on Object catch (error) {
      if (!_received.isCompleted) stop(translate(error));
    }
  }
}
