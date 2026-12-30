import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'channel_exception.dart';
import 'frame_socket.dart';

export 'channel_exception.dart';

sealed class Frame {
  const Frame();
}

class JsonFrame extends Frame {
  const JsonFrame(this.message);

  final Map<String, Object?> message;
}

class DataFrame extends Frame {
  const DataFrame(this.bytes);

  final Uint8List bytes;
}

/// Messages et blocs de données échangés avec un autre appareil.
class MessageChannel implements FrameEvents<Uint8List> {
  MessageChannel(Socket socket) : this.over(LocalLink(socket));

  MessageChannel.over(this._link) {
    _link.open(this);
  }

  static const maxData = maxFrameData;

  /// Blocs lus d'avance chez un appareil de confiance, et blocs confiés à la
  /// connexion avant d'attendre : le réseau ne reste jamais sans travail.
  static const _readAhead = 3;
  static const _sendAhead = 2;

  final FrameLink _link;
  final _arrived = Queue<Frame>();
  final _readers = Queue<Completer<Frame>>();
  ChannelException? _failure;
  Completer<void>? _room;
  int _unsent = 0;
  bool _writable = true;
  bool _trusted = false;

  /// À appeler une fois l'autre appareil authentifié.
  void trustPeer() {
    if (_trusted) return;
    _trusted = true;
    _link
      ..trust()
      ..request(_readAhead);
  }

  String get remoteAddress => _link.remoteAddress;

  int get maxJson => _trusted ? maxTrustedJson : maxUntrustedJson;

  /// Met le message en file ; un échec d'envoi apparaît à la lecture suivante.
  void send(Map<String, Object?> message) {
    final body = utf8.encode(jsonEncode(message));
    if (body.length > maxJson) throw const ChannelException('trop long');
    if (_closing == null) _link.write(jsonFrame, body);
  }

  /// Se termine quand il y a de la place pour le bloc suivant.
  Future<void> sendData(Uint8List bytes, {required Duration timeout}) async {
    if (!_writable || _closing != null) throw const ConnectionLost();
    _unsent++;
    _link.write(dataFrame, bytes);
    if (_unsent <= _sendAhead) return;
    await (_room ??= Completer<void>()).future.timeout(
      timeout,
      onTimeout: () => throw const ConnectionLost('délai dépassé'),
    );
  }

  Future<Map<String, Object?>> receive({
    Duration timeout = const Duration(seconds: 10),
  }) async => switch (await receiveFrame(timeout: timeout)) {
    JsonFrame(:final message) => message,
    DataFrame() => throw const ChannelException('données inattendues'),
  };

  Future<Frame> receiveFrame({
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (_arrived.isNotEmpty) {
      _link.request(1);
      return _arrived.removeFirst();
    }
    if (_failure case final failure?) throw failure;
    if (_closing != null) throw const ConnectionLost();
    final reader = Completer<Frame>();
    _readers.add(reader);
    _link.request(1);
    return reader.future.timeout(
      timeout,
      onTimeout: () => throw const ConnectionLost('délai dépassé'),
    );
  }

  @override
  void onFrame(int kind, Uint8List body) {
    if (_failure != null) return;
    final Frame frame;
    try {
      frame = kind == dataFrame
          ? DataFrame(body)
          : JsonFrame(jsonDecode(utf8.decode(body)) as Map<String, Object?>);
    } on Object {
      return onFailure(const ChannelException('illisible'));
    }
    if (_readers.isEmpty) {
      _arrived.add(frame);
    } else {
      _readers.removeFirst().complete(frame);
    }
  }

  @override
  void onSent() {
    _unsent--;
    if (_unsent > _sendAhead) return;
    _room?.complete();
    _room = null;
  }

  @override
  void onWriteFailure() {
    _writable = false;
    final room = _room;
    _room = null;
    room?.future.ignore();
    room?.completeError(const ConnectionLost());
  }

  @override
  void onFailure(ChannelException error) {
    _failure ??= error;
    // Les attentes abandonnées après un délai n'ont plus personne à prévenir.
    for (final reader in _readers) {
      reader.future.ignore();
      reader.completeError(_failure!);
    }
    _readers.clear();
    onWriteFailure();
  }

  /// Envoie ce qui reste, puis ferme.
  Future<void> close() => _closing ??= _link.close().whenComplete(() {
    onFailure(const ConnectionLost());
    _closed.complete();
  });

  Future<void>? _closing;
  final _closed = Completer<void>();

  /// Se termine quand cette connexion ne sert plus.
  Future<void> get closed => _closed.future;
}
