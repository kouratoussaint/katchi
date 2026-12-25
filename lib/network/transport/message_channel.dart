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

/// Messages JSON courts, précédés de leur longueur sur quatre octets.
class MessageChannel {
  MessageChannel(this._socket) : _input = StreamIterator(_socket) {
    // Une coupure est signalée à la lecture ; ne pas la laisser remonter seule.
    unawaited(_socket.done.then((_) {}, onError: (_) {}));
  }

  /// Largement suffisant ici ; empêche un pair de remplir la mémoire.
  static const maxLength = 16 * 1024;

  final Socket _socket;
  final StreamIterator<Uint8List> _input;
  final _buffer = BytesBuilder(copy: false);

  void send(Map<String, Object?> message) {
    final body = utf8.encode(jsonEncode(message));
    if (body.length > maxLength) throw const ChannelException('trop long');
    final header = ByteData(4)..setUint32(0, body.length);
    _socket.add([...header.buffer.asUint8List(), ...body]);
  }

  Future<Map<String, Object?>> receive({
    Duration timeout = const Duration(seconds: 10),
  }) => _receive().timeout(
    timeout,
    onTimeout: () => throw const ChannelException('délai dépassé'),
  );

  Future<Map<String, Object?>> _receive() async {
    final length = ByteData.sublistView(await _take(4)).getUint32(0);
    if (length > maxLength) throw const ChannelException('trop long');
    try {
      return jsonDecode(utf8.decode(await _take(length)))
          as Map<String, Object?>;
    } on ChannelException {
      rethrow;
    } on Object {
      throw const ChannelException('illisible');
    }
  }

  Future<Uint8List> _take(int length) async {
    while (_buffer.length < length) {
      final bool more;
      try {
        more = await _input.moveNext();
      } on Object {
        throw const ChannelException('connexion perdue');
      }
      if (!more) throw const ChannelException('connexion fermée');
      _buffer.add(_input.current);
    }
    final all = _buffer.takeBytes();
    _buffer.add(Uint8List.sublistView(all, length));
    return Uint8List.sublistView(all, 0, length);
  }

  /// Envoie ce qui reste, puis ferme.
  Future<void> close() async {
    try {
      await _socket.flush().timeout(const Duration(seconds: 2));
      await _socket.close().timeout(const Duration(seconds: 2));
    } on Object {
      // Déjà fermée par l'autre appareil.
    }
    _socket.destroy();
  }
}
