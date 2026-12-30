import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'channel_exception.dart';

const jsonFrame = 1;
const dataFrame = 2;

/// Largement suffisant avant authentification ; empêche un inconnu de remplir
/// la mémoire.
const maxUntrustedJson = 16 * 1024;
const maxTrustedJson = 64 * 1024;
const maxFrameData = 4 * 1024 * 1024;

/// Ce qu'une connexion raconte à qui l'utilise.
/// [B] : corps d'une trame, en un seul tenant ou en morceaux pas encore réunis.
abstract interface class FrameEvents<B> {
  void onFrame(int kind, B body);

  /// Un bloc de données est parti.
  void onSent();

  /// Plus rien ne partira. L'autre appareil a pu dire pourquoi avant de
  /// fermer : la lecture continue.
  void onWriteFailure();

  /// Plus rien ne sera lu.
  void onFailure(ChannelException error);
}

/// Une connexion vue par trames, ici ou dans un autre isolat.
abstract interface class FrameLink {
  String get remoteAddress;

  void open(FrameEvents<Uint8List> events);

  /// À appeler une fois l'autre appareil authentifié.
  void trust();

  /// Permet de lire [count] trames de plus. Sans demande, rien n'est lu : la
  /// mémoire reste bornée.
  void request(int count);

  void write(int kind, Uint8List body);

  /// Envoie ce qui reste, puis ferme.
  Future<void> close();
}

/// Trames sur la connexion TLS. Format : docs/protocol/transfert.md.
class FrameSocket {
  FrameSocket(this._socket) : _input = StreamIterator(_socket) {
    // Une coupure est signalée à la lecture ; ne pas la laisser remonter seule.
    unawaited(_socket.done.then((_) {}, onError: (_) {}));
  }

  final Socket _socket;
  final StreamIterator<Uint8List> _input;

  /// Lu et pas encore rendu.
  final _pieces = <Uint8List>[];
  int _length = 0;
  late final FrameEvents<List<Uint8List>> _events;
  Future<void> _writes = Future.value();
  Future<void>? _reading;
  Future<void>? _closing;
  bool _trusted = false;
  int _wanted = 0;

  late final String remoteAddress = _socket.remoteAddress.address;

  void open(FrameEvents<List<Uint8List>> events) => _events = events;

  void trust() => _trusted = true;

  void request(int count) {
    _wanted += count;
    _reading ??= _read().whenComplete(() => _reading = null);
  }

  Future<void> _read() async {
    try {
      while (_wanted > 0 && _closing == null) {
        _wanted--;
        final (kind, body) = await _next();
        _events.onFrame(kind, body);
      }
    } on ChannelException catch (error) {
      _wanted = 0;
      _events.onFailure(error);
    }
  }

  Future<(int, List<Uint8List>)> _next() async {
    final header = ByteData.sublistView(joinPieces(await _take(5)));
    final kind = header.getUint8(0);
    final length = header.getUint32(1);
    final allowed = switch (kind) {
      jsonFrame => length <= (_trusted ? maxTrustedJson : maxUntrustedJson),
      dataFrame => _trusted && length <= maxFrameData,
      // Les versions 0.2 et antérieures n'avaient pas de genre de trame.
      0 => throw const ChannelException(oldVersion),
      _ => false,
    };
    if (!allowed) throw const ChannelException('trame refusée');
    return (kind, await _take(length));
  }

  /// Les morceaux ne sont pas réunis ici : une copie de moins par bloc.
  Future<List<Uint8List>> _take(int length) async {
    while (_length < length) {
      final bool more;
      try {
        more = await _input.moveNext();
      } on Object {
        throw const ConnectionLost();
      }
      if (!more) throw const ConnectionLost('connexion fermée');
      _pieces.add(_input.current);
      _length += _input.current.length;
    }
    final taken = <Uint8List>[];
    var left = length;
    var used = 0;
    while (left > 0) {
      final piece = _pieces[used];
      if (piece.length > left) {
        taken.add(Uint8List.sublistView(piece, 0, left));
        _pieces[used] = Uint8List.sublistView(piece, left);
        break;
      }
      taken.add(piece);
      left -= piece.length;
      used++;
    }
    _pieces.removeRange(0, used);
    _length -= length;
    return taken;
  }

  void write(int kind, Uint8List body) {
    // Une seule écriture à la fois : dart:io interdit d'écrire pendant flush.
    // Le bloc suivant attend que le système ait pris celui-ci : l'envoi avance
    // au rythme du réseau, sans accumuler en mémoire.
    _writes = _writes.then((_) async {
      final header = ByteData(5)
        ..setUint8(0, kind)
        ..setUint32(1, body.length);
      _socket.add(header.buffer.asUint8List());
      _socket.add(body);
      await _socket.flush();
      if (kind == dataFrame) _events.onSent();
    });
    unawaited(_writes.catchError((_) => _events.onWriteFailure()));
  }

  /// Fermer avec des données non lues ferait couper la connexion par le
  /// système, et l'autre appareil perdrait le dernier message : on lit donc
  /// jusqu'à ce qu'il ferme à son tour.
  Future<void> close() => _closing ??= _close();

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
  }

  Future<void> _drain() async {
    // Une lecture en cours finit d'abord : deux à la fois sont interdites.
    await _reading;
    try {
      while (await _input.moveNext()) {}
    } on Object {
      // Coupée : il n'y a plus rien à lire.
    }
  }
}

Uint8List joinPieces(List<Uint8List> pieces) {
  if (pieces.length == 1) return pieces.single;
  final all = BytesBuilder(copy: false);
  pieces.forEach(all.add);
  return all.takeBytes();
}

/// Connexion gardée dans cet isolat, pour les essais et les petits échanges.
class LocalLink implements FrameLink, FrameEvents<List<Uint8List>> {
  LocalLink(Socket socket) : _socket = FrameSocket(socket) {
    _socket.open(this);
  }

  final FrameSocket _socket;
  late final FrameEvents<Uint8List> _events;

  @override
  String get remoteAddress => _socket.remoteAddress;

  @override
  void open(FrameEvents<Uint8List> events) => _events = events;

  @override
  void trust() => _socket.trust();

  @override
  void request(int count) => _socket.request(count);

  @override
  void write(int kind, Uint8List body) => _socket.write(kind, body);

  @override
  Future<void> close() => _socket.close();

  @override
  void onFrame(int kind, List<Uint8List> body) =>
      _events.onFrame(kind, joinPieces(body));

  @override
  void onSent() => _events.onSent();

  @override
  void onWriteFailure() => _events.onWriteFailure();

  @override
  void onFailure(ChannelException error) => _events.onFailure(error);
}
