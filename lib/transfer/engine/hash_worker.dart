import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Calcule les empreintes SHA-256 hors du fil d'affichage, dans l'ordre reçu.
class HashWorker {
  HashWorker._(
    this._isolate,
    this._commands,
    this._port,
    Stream<dynamic> replies,
  ) {
    replies.listen((reply) {
      switch (reply) {
        case final int length:
          _pending -= length;
          if (_pending <= _maxPending) {
            _room?.complete();
            _room = null;
          }
        case final Uint8List digest:
          _digests.removeAt(0).complete(digest);
      }
    });
  }

  static Future<HashWorker> start() async {
    final replies = ReceivePort();
    final isolate = await Isolate.spawn(_run, replies.sendPort);
    final stream = replies.asBroadcastStream();
    final commands = await stream.first as SendPort;
    return HashWorker._(isolate, commands, replies, stream);
  }

  /// Au-delà, l'appelant attend : la mémoire reste bornée.
  static const _maxPending = 8 * 1024 * 1024;

  final Isolate _isolate;
  final SendPort _commands;
  final ReceivePort _port;
  final _digests = <Completer<Uint8List>>[];
  int _pending = 0;
  Completer<void>? _room;

  Future<void> add(Uint8List bytes) async {
    _pending += bytes.length;
    _commands.send(TransferableTypedData.fromList([bytes]));
    if (_pending > _maxPending) await (_room ??= Completer<void>()).future;
  }

  /// Empreinte de tout ce qui a été ajouté depuis la précédente.
  Future<Uint8List> finish() {
    final digest = Completer<Uint8List>();
    _digests.add(digest);
    _commands.send(null);
    return digest.future;
  }

  void stop() {
    _isolate.kill(priority: Isolate.immediate);
    _port.close();
    _room?.complete();
    _room = null;
  }

  static void _run(SendPort replies) {
    final commands = ReceivePort();
    replies.send(commands.sendPort);
    var output = _DigestSink();
    var input = sha256.startChunkedConversion(output);
    commands.listen((command) {
      if (command is TransferableTypedData) {
        final bytes = command.materialize().asUint8List();
        input.add(bytes);
        replies.send(bytes.length);
      } else {
        input.close();
        replies.send(Uint8List.fromList(output.value!.bytes));
        output = _DigestSink();
        input = sha256.startChunkedConversion(output);
      }
    });
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
