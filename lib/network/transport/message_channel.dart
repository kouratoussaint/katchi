import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Message reçu illisible, trop long ou connexion fermée trop tôt.
class ChannelException implements Exception {
  const ChannelException(this.reason);

  final String reason;

  @override
  String toString() => 'ChannelException($reason)';
}

/// La connexion a cessé de fonctionner. Contrairement aux autres erreurs, un
/// transfert peut reprendre sur une nouvelle connexion.
class ConnectionLost extends ChannelException {
  const ConnectionLost([super.reason = 'connexion perdue']);
}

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

const oldVersion = 'ancienne version';

/// Trames sur la connexion TLS. Format : docs/protocol/transfert.md.
class MessageChannel {
  MessageChannel(this._socket) : _input = StreamIterator(_socket) {
    // Une coupure est signalée à la lecture ; ne pas la laisser remonter seule.
    unawaited(_socket.done.then((_) {}, onError: (_) {}));
  }

  /// Largement suffisant avant authentification ; empêche un inconnu de
  /// remplir la mémoire.
  static const _maxJson = 16 * 1024;
  static const _maxTrustedJson = 64 * 1024;
  static const maxData = 4 * 1024 * 1024;

  static const _json = 1;
  static const _data = 2;

  final Socket _socket;
  final StreamIterator<Uint8List> _input;
  final _buffer = BytesBuilder(copy: false);
  Future<void> _writes = Future.value();
  Future<Frame?> _reads = Future.value();
  bool _trusted = false;

  /// À appeler une fois l'autre appareil authentifié.
  void trustPeer() => _trusted = true;

  String get remoteAddress => _socket.remoteAddress.address;

  int get maxJson => _trusted ? _maxTrustedJson : _maxJson;

  /// Met le message en file ; un échec d'envoi apparaît à la lecture suivante.
  void send(Map<String, Object?> message) {
    final body = utf8.encode(jsonEncode(message));
    if (body.length > maxJson) throw const ChannelException('trop long');
    unawaited(_write(_json, body).catchError((_) {}));
  }

  /// Se termine quand le système a pris les données en charge : l'expéditeur
  /// avance au rythme du réseau, sans accumuler en mémoire.
  Future<void> sendData(List<int> bytes, {required Duration timeout}) async {
    try {
      await _write(_data, bytes).timeout(timeout);
    } on Object {
      throw const ConnectionLost();
    }
  }

  Future<void> _write(int kind, List<int> body) {
    // Une seule écriture à la fois : dart:io interdit d'écrire pendant flush.
    return _writes = _writes.then((_) async {
      final header = ByteData(5)
        ..setUint8(0, kind)
        ..setUint32(1, body.length);
      _socket.add(header.buffer.asUint8List());
      _socket.add(body);
      await _socket.flush();
    });
  }

  Future<Map<String, Object?>> receive({
    Duration timeout = const Duration(seconds: 10),
  }) async => switch (await receiveFrame(timeout: timeout)) {
    JsonFrame(:final message) => message,
    DataFrame() => throw const ChannelException('données inattendues'),
  };

  Future<Frame> receiveFrame({Duration timeout = const Duration(seconds: 10)}) {
    final frame = _reads.then((_) => _receive());
    _reads = frame;
    return frame.timeout(
      timeout,
      onTimeout: () => throw const ConnectionLost('délai dépassé'),
    );
  }

  Future<Frame> _receive() async {
    final header = ByteData.sublistView(await _take(5));
    final kind = header.getUint8(0);
    final length = header.getUint32(1);
    switch (kind) {
      case _data when _trusted && length <= maxData:
        return DataFrame(await _take(length));
      case _json when length <= maxJson:
        try {
          return JsonFrame(
            jsonDecode(utf8.decode(await _take(length)))
                as Map<String, Object?>,
          );
        } on ChannelException {
          rethrow;
        } on Object {
          throw const ChannelException('illisible');
        }
      case 0:
        // Les versions 0.2 et antérieures n'avaient pas de genre de trame.
        throw const ChannelException(oldVersion);
      default:
        throw const ChannelException('trame refusée');
    }
  }

  Future<Uint8List> _take(int length) async {
    while (_buffer.length < length) {
      final bool more;
      try {
        more = await _input.moveNext();
      } on Object {
        throw const ConnectionLost();
      }
      if (!more) throw const ConnectionLost('connexion fermée');
      _buffer.add(_input.current);
    }
    final all = _buffer.takeBytes();
    if (all.length > length) _buffer.add(Uint8List.sublistView(all, length));
    return Uint8List.sublistView(all, 0, length);
  }

  /// Envoie ce qui reste, puis ferme.
  ///
  /// Fermer avec des données non lues ferait couper la connexion par le
  /// système, et l'autre appareil perdrait le dernier message : on lit donc
  /// jusqu'à ce qu'il ferme à son tour.
  Future<void> close() => _closing ??= _close();

  Future<void>? _closing;
  final _closed = Completer<void>();

  /// Se termine quand cette connexion ne sert plus.
  Future<void> get closed => _closed.future;

  Future<void> _close() async {
    const patience = Duration(seconds: 3);
    try {
      final drained = _drain();
      await _writes.timeout(patience);
      await _socket.flush();
      unawaited(_socket.close().then((_) {}, onError: (_) {}));
      await drained.timeout(patience);
    } on Object {
      // Déjà fermée par l'autre appareil.
    }
    _socket.destroy();
    _closed.complete();
  }

  Future<void> _drain() async {
    try {
      await _reads;
    } on Object {
      // La dernière lecture s'est achevée sur une erreur, déjà signalée.
    }
    try {
      while (await _input.moveNext()) {}
    } on Object {
      // Connexion coupée.
    }
  }
}
