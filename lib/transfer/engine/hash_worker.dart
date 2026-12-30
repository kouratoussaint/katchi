import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'system_digest.dart';

/// Empreintes SHA-256 des fichiers d'un transfert, dans l'ordre reçu.
abstract interface class FileHash {
  /// Se termine quand il y a de la place pour la suite.
  Future<void> add(Uint8List bytes);

  /// Empreinte de tout ce qui a été ajouté depuis la précédente.
  Future<Uint8List> finish();

  void stop();
}

typedef FileHashFactory = Future<FileHash> Function();

/// Calcule hors du fil d'affichage.
class HashWorker implements FileHash {
  HashWorker._(this._commands, this._port, Stream<dynamic> replies) {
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
    await Isolate.spawn(_run, replies.sendPort);
    final stream = replies.asBroadcastStream();
    final commands = await stream.first as SendPort;
    return HashWorker._(commands, replies, stream);
  }

  /// Au-delà, l'appelant attend : la mémoire reste bornée.
  static const _maxPending = 8 * 1024 * 1024;

  final SendPort _commands;
  final ReceivePort _port;
  final _digests = <Completer<Uint8List>>[];
  int _pending = 0;
  Completer<void>? _room;

  @override
  Future<void> add(Uint8List bytes) async {
    _pending += bytes.length;
    _commands.send(TransferableTypedData.fromList([bytes]));
    if (_pending > _maxPending) await (_room ??= Completer<void>()).future;
  }

  @override
  Future<Uint8List> finish() {
    final digest = Completer<Uint8List>();
    _digests.add(digest);
    _commands.send(true);
    return digest.future;
  }

  @override
  void stop() {
    // Pas d'arrêt forcé : la mémoire du système doit être rendue.
    _commands.send(false);
    _port.close();
    _room?.complete();
    _room = null;
  }

  static void _run(SendPort replies) {
    final commands = ReceivePort();
    replies.send(commands.sendPort);
    var digest = RunningDigest();
    commands.listen((command) {
      switch (command) {
        case final TransferableTypedData data:
          final bytes = data.materialize().asUint8List();
          digest.add(bytes);
          replies.send(bytes.length);
        case true:
          replies.send(digest.finish());
          digest.dispose();
          digest = RunningDigest();
        default:
          digest.dispose();
          commands.close();
      }
    });
  }
}
