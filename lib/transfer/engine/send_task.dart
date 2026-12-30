import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../../core/models/transfer.dart';
import '../../network/transport/message_channel.dart';
import '../../storage/received_files.dart';
import '../protocol/manifest.dart';
import 'hash_worker.dart';
import 'transfer_task.dart';

/// Contenu à envoyer, lu en flux à partir d'une position.
class SourceFile {
  const SourceFile({required this.entry, required this.open});

  final ManifestEntry entry;
  final Stream<List<int>> Function(int start) open;
}

/// Envoie des fichiers à un appareil déjà authentifié.
class SendTask extends TransferTask {
  /// [again] désigne un envoi arrêté avant la fin : le destinataire dit alors
  /// où continuer.
  SendTask({
    required this.files,
    this.again,
    this.group,
    this.blockSize = 1024 * 1024,
    this.newHash = HashWorker.start,
  }) : assert(blockSize <= MessageChannel.maxData),
       totalBytes = files.fold(
         0,
         (sum, file) => sum + (file.entry.isFolder ? 0 : file.entry.size),
       );

  final List<SourceFile> files;
  final String? again;

  /// Groupe avec qui ces fichiers sont partagés.
  final String? group;

  /// Taille des trames de données.
  final int blockSize;
  final FileHashFactory newHash;
  final int totalBytes;

  @override
  String? token;

  @override
  int kept = 0;

  @override
  int alreadyKept = 0;

  int _confirmed = 0;
  int _index = 0;
  int _indexStart = 0;
  bool _sending = false;
  bool _interrupted = false;
  DateTime _lastSent = DateTime.now();
  Completer<void> _received = Completer<void>();

  /// Se termine quand le destinataire a tout vérifié et enregistré.
  ///
  /// [reconnect] ouvre une nouvelle session avec le même appareil après une
  /// coupure. Sans lui, une coupure met fin au transfert.
  Future<void> run(
    MessageChannel channel, {
    Future<MessageChannel> Function()? reconnect,
  }) => runWith(channel, () async {
    checkEnd(await online(channel.receive()));
    _sendOffer(channel);
    publish(const TransferUpdate(status: TransferStatus.waitingForApproval));
    final answer = await online(
      channel.receive(
        timeout:
            (group == null ? approvalTimeout : groupApprovalTimeout) +
            const Duration(seconds: 10),
      ),
    );
    checkEnd(answer);
    final token = answer['token'];
    final from = answer['from'] ?? 0;
    if (answer['t'] != 'accept' ||
        token is! String ||
        from is! int ||
        from < 0 ||
        from > (again == null ? 0 : files.length)) {
      throw const ChannelException('réponse');
    }
    this.token = token;
    kept = alreadyKept = from;
    _confirmed = files
        .take(from)
        .fold(0, (sum, file) => sum + max(0, file.entry.size));
    channel.send({'t': 'start', 'token': token});

    (int, int)? position = (from, 0);
    while (position != null) {
      try {
        return await _sendFrom(position);
      } on ConnectionLost {
        breakConnection();
        if (reconnect == null) rethrow;
        position = await _resumeSession(reconnect);
      }
    }
  });

  /// Le compte vient du destinataire, qui seul sait ce qu'il a rangé. Une
  /// ancienne version de KATCHI n'en dit rien, et ne garde rien.
  void _readKept(Map<String, Object?> message) {
    final count = message['kept'];
    if (count is int && count > kept && count <= files.length) kept = count;
  }

  @override
  void readEnd(Map<String, Object?> message) => _readKept(message);

  @override
  void pause() => _tellPaused(true);

  @override
  void resume() => _tellPaused(false);

  /// L'expéditeur décide de la pause ; le destinataire ne fait que demander.
  /// Les deux écrans montrent ainsi toujours le même état.
  void _tellPaused(bool paused) {
    final channel = connection;
    if (channel == null || !_sending) return;
    setPaused(paused: paused);
    channel.send({'t': isPaused ? 'pause' : 'play'});
    _publish();
  }

  void _sendOffer(MessageChannel channel) {
    channel.send({
      't': 'offer',
      'count': files.length,
      'bytes': totalBytes,
      'again': ?again,
      'group': ?group,
    });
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

  /// Envoie tout ce qui suit la position [start] : fichier et octet.
  Future<void> _sendFrom((int, int) start) async {
    final channel = connection!;
    _received = Completer<void>();
    unawaited(_received.future.then((_) {}, onError: (_) {}));
    _sending = true;
    _interrupted = false;
    if (isPaused) channel.send({'t': 'pause'});
    _publish();
    unawaited(_listen(channel));
    final alive = Timer.periodic(keepAliveEvery, (_) {
      // En pause, ou source lente comme un document en ligne.
      if (DateTime.now().difference(_lastSent) >= keepAliveEvery) {
        channel.send({'t': 'wait'});
      }
    });
    final hash = await newHash();
    try {
      for (var i = start.$1; i < files.length; i++) {
        if (files[i].entry.isFolder) continue;
        await _sendFile(channel, hash, i, i == start.$1 ? start.$2 : 0);
      }
    } finally {
      alive.cancel();
      hash.stop();
      _sending = false;
    }
    channel.send({'t': 'done'});
    publish(
      TransferUpdate(
        status: TransferStatus.verifying,
        transferredBytes: totalBytes,
        fileIndex: files.length - 1,
      ),
    );
    await online(_received.future);
  }

  /// Rouvre la session. Rend la position où continuer, ou rien si le
  /// destinataire avait déjà tout enregistré.
  Future<(int, int)?> _resumeSession(
    Future<MessageChannel> Function() reconnect,
  ) async {
    _interrupted = true;
    _publish();
    final waiting = Stopwatch()..start();
    var delay = const Duration(seconds: 1);
    while (true) {
      await guard(Future<void>.delayed(delay));
      if (waiting.elapsed > sessionTimeout) {
        throw const TransferStopped.failed(TransferFailure.connectionLost);
      }
      if (delay < const Duration(seconds: 5)) delay *= 2;
      final opening = reconnect();
      try {
        final channel = await guard(opening);
        checkEnd(await guard(channel.receive()));
        channel.send({'t': 'resume', 'token': token});
        while (true) {
          final answer = await guard(
            channel.receive(timeout: transferIdleTimeout),
          );
          checkEnd(answer);
          switch (answer) {
            case {'t': 'progress'}:
              continue;
            case {'t': 'received'}:
              kept = files.length;
              attach(channel);
              return null;
            case {'t': 'resumed', 'i': final int index, 'from': final int from}
                when _isPosition(index, from):
              attach(channel);
              return (index, from);
            default:
              throw const ChannelException('reprise');
          }
        }
      } on Object {
        unawaited(
          opening.then((late) => late.close()).then((_) {}, onError: (_) {}),
        );
        // Arrêt voulu ici, ou session refusée par l'autre appareil.
        if (isStopped) rethrow;
      }
    }
  }

  bool _isPosition(int index, int from) {
    if (index == files.length) return from == 0;
    if (index < 0 || index > files.length || from < 0) return false;
    return from == 0 || from <= files[index].entry.size;
  }

  Future<void> _sendFile(
    MessageChannel channel,
    FileHash hash,
    int index,
    int from,
  ) async {
    final file = files[index];
    final size = file.entry.size;
    channel.send({'t': 'file', 'i': index, 'from': from});
    var sent = from;
    // L'empreinte couvre toujours le fichier entier. Après une reprise, elle
    // est recalculée à part, pendant l'envoi de la suite.
    final whole = from == 0 ? null : _hashWhole(hash, file);
    whole?.ignore();
    await _read(file, from, (block) async {
      await whilePaused();
      sent += block.length;
      if (sent > size) {
        throw const TransferStopped.failed(TransferFailure.sourceChanged);
      }
      if (whole == null) await guard(hash.add(block));
      await online(channel.sendData(block, timeout: transferIdleTimeout));
      _lastSent = DateTime.now();
    });
    if (sent != size) {
      throw const TransferStopped.failed(TransferFailure.sourceChanged);
    }
    channel.send({
      't': 'end',
      'i': index,
      'sha256': base64.encode(await online(whole ?? hash.finish())),
    });
  }

  Future<Uint8List> _hashWhole(FileHash hash, SourceFile file) async {
    await _read(file, 0, (block) => online(hash.add(block)));
    return hash.finish();
  }

  Future<void> _read(
    SourceFile file,
    int start,
    Future<void> Function(Uint8List block) use,
  ) async {
    try {
      final blocks = StreamIterator(_blocks(file.open(start), blockSize));
      try {
        while (await online(blocks.moveNext())) {
          await use(blocks.current);
        }
      } finally {
        await blocks.cancel();
      }
    } on Object catch (error) {
      if (error is! FileSystemException &&
          error is! StorageDenied &&
          error is! MissingFile) {
        rethrow;
      }
      throw const TransferStopped.failed(TransferFailure.accessDenied);
    }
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
        status: _interrupted
            ? TransferStatus.interrupted
            : isPaused
            ? TransferStatus.paused
            : TransferStatus.running,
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
            _readKept(message);
            final bytes = message['bytes'];
            if (bytes is int && bytes >= _confirmed && bytes <= totalBytes) {
              _confirmed = bytes;
              if (_sending) _publish();
            }
          case 'pause':
            _tellPaused(true);
          case 'play':
            _tellPaused(false);
          case 'received':
            kept = files.length;
            if (!_received.isCompleted) _received.complete();
            return;
        }
      }
    } on ConnectionLost {
      if (identical(connection, channel)) breakConnection();
    } on Object catch (error) {
      if (identical(connection, channel)) stop(translate(error));
    }
  }
}
