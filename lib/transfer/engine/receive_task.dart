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

/// Accueille une session entrante et rend son premier message : une
/// proposition, ou la reprise d'un transfert interrompu.
Future<Map<String, Object?>> greetSender(MessageChannel channel) {
  channel.send({'t': 'ready'});
  return channel.receive();
}

/// Reçoit des fichiers d'un appareil déjà authentifié et associé.
class ReceiveTask extends TransferTask {
  ReceiveTask({required this.storage});

  final ReceivedFiles storage;

  late final List<ManifestEntry> entries;
  late final int totalBytes;
  final _decision = Completer<bool>();

  String? _token;
  bool _interrupted = false;
  bool _saved = false;

  /// Nouvelle connexion, en attente d'être utilisée.
  MessageChannel? _incoming;
  Completer<void>? _arrival;

  /// Premier fichier incomplet, octets déjà enregistrés, et total.
  int _index = 0;
  int _written = 0;
  int _done = 0;
  ReceivedOutput? _output;

  int _reported = -1;
  int _silence = 0;

  static const _progressEvery = Duration(milliseconds: 200);

  void accept() => _decide(true);
  void refuse() => _decide(false);

  void _decide(bool accepted) {
    if (!_decision.isCompleted) _decision.complete(accepted);
  }

  @override
  void pause() => connection?.send({'t': 'pause'});

  @override
  void resume() => connection?.send({'t': 'play'});

  bool get isInterrupted => _interrupted;

  /// Vrai si [token] ouvre cette session. L'identité de l'appareil doit déjà
  /// avoir été contrôlée.
  bool opens(Object? token) {
    final own = _token;
    return own != null &&
        token is String &&
        constantTimeEquals(utf8.encode(token), utf8.encode(own));
  }

  /// Poursuit sur une nouvelle connexion, même si la perte de l'ancienne
  /// n'avait pas encore été remarquée ici.
  void resumeOn(MessageChannel channel) {
    if (_saved) {
      channel.send({'t': 'received'});
      unawaited(channel.close());
      return;
    }
    if (isStopped) {
      channel.send({'t': 'cancel'});
      unawaited(channel.close());
      return;
    }
    unawaited(_incoming?.close());
    _incoming = channel;
    breakConnection();
    if (_arrival case final arrival? when !arrival.isCompleted) {
      arrival.complete();
    }
  }

  /// [offer] est le premier message de l'expéditeur. [onRequest] est appelé
  /// quand la proposition est complète et contrôlée, [onAccepted] quand la
  /// personne l'a acceptée. Se termine quand tout est vérifié et enregistré.
  ///
  /// Si [resumable] est faux, une coupure met fin au transfert.
  Future<void> run(
    MessageChannel channel,
    Map<String, Object?> offer, {
    required void Function() onRequest,
    void Function()? onAccepted,
    bool resumable = true,
  }) => runWith(channel, () async {
    await _readOffer(channel, offer);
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
    final hash = await HashWorker.start();
    Timer? timer;
    try {
      _token = base64.encode(secureRandomBytes(32));
      channel.send({'t': 'accept', 'token': _token});
      _report();
      timer = Timer.periodic(_progressEvery, (_) => _report());
      Future<Map<String, Object?>>? start = next;
      while (true) {
        try {
          if (start != null) {
            final message = await online(start);
            checkEnd(message);
            if (message['t'] != 'start' || !opens(message['token'])) {
              throw const ChannelException('jeton');
            }
          }
          await _receiveRest(batch, hash);
          break;
        } on ConnectionLost {
          breakConnection();
          if (!resumable) rethrow;
          await _awaitReturn();
          // La reprise a déjà prouvé la connaissance du jeton.
          start = null;
        }
      }
      await batch.commit();
      _saved = true;
      (_incoming ?? connection)?.send({'t': 'received'});
    } on Object {
      try {
        await _output?.close();
      } on Object {
        // Le lot entier est effacé juste après.
      }
      await batch.discard();
      rethrow;
    } finally {
      timer?.cancel();
      hash.stop();
      final incoming = _incoming;
      if (incoming != null) unawaited(incoming.close());
    }
  });

  /// Garde tout ce qui est déjà enregistré en attendant l'expéditeur.
  Future<void> _awaitReturn() async {
    _interrupted = true;
    _publish();
    if (_incoming == null) {
      final arrival = _arrival = Completer<void>();
      await guard(
        arrival.future.timeout(
          sessionTimeout,
          onTimeout: () => throw const TransferStopped.failed(
            TransferFailure.connectionLost,
          ),
        ),
      );
    }
    final channel = _incoming!;
    _incoming = null;
    attach(channel);
    _interrupted = false;
    // L'expéditeur annoncera de nouveau une pause encore voulue.
    setPaused(paused: false);
    channel.send({'t': 'resumed', 'i': _index, 'from': _written});
    _reported = -1;
    _report();
  }

  Future<void> _readOffer(
    MessageChannel channel,
    Map<String, Object?> offer,
  ) async {
    Future<Map<String, Object?>> next() async {
      final message = await online(channel.receive());
      checkEnd(message);
      return message;
    }

    checkEnd(offer);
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

  Future<void> _receiveRest(ReceivedBatch batch, HashWorker hash) async {
    while (_index < entries.length) {
      final entry = entries[_index];
      if (entry.isFolder) {
        await batch.createFolder(entry.path);
      } else {
        final file = await _nextMessage('file');
        if (file['i'] != _index || file['from'] != _written) {
          throw const ChannelException('position');
        }
        final output = _output ??= await batch.createFile(entry.path);
        while (_written < entry.size) {
          final frame = await _next();
          if (frame is! DataFrame ||
              frame.bytes.isEmpty ||
              _written + frame.bytes.length > entry.size) {
            throw const ChannelException('taille');
          }
          await guard(hash.add(frame.bytes));
          await output.write(frame.bytes);
          _written += frame.bytes.length;
          _done += frame.bytes.length;
        }
        final end = await _nextMessage('end');
        final expected = base64.decode('${end['sha256']}');
        if (!constantTimeEquals(expected, await guard(hash.finish()))) {
          throw const TransferStopped.failed(TransferFailure.integrity);
        }
        await output.close();
        _output = null;
      }
      _index++;
      _written = 0;
    }
    await _nextMessage('done');
  }

  Future<Frame> _next() async {
    while (true) {
      final channel = connection;
      if (channel == null) throw const ConnectionLost();
      final frame = await online(
        channel.receiveFrame(timeout: transferIdleTimeout),
      );
      if (frame is! JsonFrame) return frame;
      checkEnd(frame.message);
      switch (frame.message['t']) {
        case 'wait':
          continue;
        case 'pause':
          setPaused(paused: true);
          _publish();
        case 'play':
          setPaused(paused: false);
          _publish();
        default:
          return frame;
      }
    }
  }

  Future<Map<String, Object?>> _nextMessage(String type) async {
    final frame = await _next();
    if (frame is! JsonFrame || frame.message['t'] != type) {
      throw const ChannelException('ordre');
    }
    return frame.message;
  }

  /// Rapport régulier, même sans nouveauté : l'expéditeur sait alors que cet
  /// appareil travaille encore, par exemple pendant l'enregistrement final.
  void _report() {
    final channel = connection;
    if (channel == null) return;
    _silence++;
    if (_done == _reported && _progressEvery * _silence < keepAliveEvery) {
      return;
    }
    _silence = 0;
    _reported = _done;
    channel.send({'t': 'progress', 'bytes': _done});
    _publish();
  }

  void _publish() {
    final finished = _index >= entries.length;
    publish(
      TransferUpdate(
        status: _interrupted
            ? TransferStatus.interrupted
            : isPaused
            ? TransferStatus.paused
            : finished || (_done == totalBytes && _index == entries.length - 1)
            ? TransferStatus.verifying
            : TransferStatus.running,
        transferredBytes: _done,
        fileIndex: finished ? entries.length - 1 : _index,
        fileBytes: _written,
      ),
    );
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
