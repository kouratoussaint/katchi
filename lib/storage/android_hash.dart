import 'dart:async';

import 'package:flutter/services.dart';

import '../transfer/engine/hash_worker.dart';

/// Empreintes calculées par Android, avec les instructions du processeur
/// prévues pour cela. Celles écrites en Dart limitaient les petits téléphones.
class AndroidHash implements FileHash {
  AndroidHash._(this._id);

  static Future<FileHash> start() async {
    try {
      return AndroidHash._((await _channel.invokeMethod<int>('start'))!);
    } on Object {
      return HashWorker.start();
    }
  }

  static const _channel = MethodChannel('katchi/hash');

  /// Au-delà, l'appelant attend : la mémoire reste bornée.
  static const _maxPending = 4;

  final int _id;
  int _pending = 0;
  Object? _failure;
  Completer<void>? _room;

  @override
  Future<void> add(Uint8List bytes) async {
    _pending++;
    unawaited(_pass(bytes));
    while (_pending > _maxPending) {
      await (_room ??= Completer<void>()).future;
    }
  }

  Future<void> _pass(Uint8List bytes) async {
    try {
      await _channel.invokeMethod<void>('add', [_id, bytes]);
    } on Object catch (error) {
      _failure ??= error;
    }
    _pending--;
    _room?.complete();
    _room = null;
  }

  @override
  Future<Uint8List> finish() async {
    // Les appels arrivent dans l'ordre : tout est déjà ajouté.
    final digest = await _channel.invokeMethod<Uint8List>('finish', _id);
    if (_failure case final failure?) throw failure;
    return digest!;
  }

  @override
  void stop() => unawaited(
    _channel.invokeMethod<void>('stop', _id).then((_) {}, onError: (_) {}),
  );
}
