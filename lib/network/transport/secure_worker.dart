import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import 'frame_socket.dart';
import 'message_channel.dart';

/// Connexions chiffrées, chacune à l'écart du fil d'affichage.
///
/// Dart chiffre par paquets de 8 Kio, avec un aller-retour par paquet dans la
/// boucle de l'isolat. Sur celui de l'écran, un téléphone plafonnait à 5 Mo/s
/// (mesure du 30/12/2026, tool/mesure_app.dart). Seules des trames entières
/// passent donc d'un isolat à l'autre.

enum _Order { trust, close, stop }

/// Résultat de [connectSecurely].
class SecureConnection {
  const SecureConnection(this.channel, this.fingerprint);

  final MessageChannel channel;

  /// Empreinte du certificat présenté.
  final Uint8List fingerprint;
}

/// Le certificat présenté n'est pas celui attendu.
class WrongCertificate implements Exception {
  const WrongCertificate();
}

typedef _Target = ({
  SendPort reply,
  String address,
  int port,
  List<int>? expected,
  Duration timeout,
});

Future<SecureConnection> connectSecurely(
  String address,
  int port, {
  required List<int>? expected,
  required Duration timeout,
}) async {
  final answers = ReceivePort();
  final worker = await Isolate.spawn(
    _connect,
    (
      reply: answers.sendPort,
      address: address,
      port: port,
      expected: expected,
      timeout: timeout,
    ),
    onExit: answers.sendPort,
    debugName: 'connexion',
  );
  final answer = await answers.first.timeout(
    timeout * 2,
    onTimeout: () => worker.kill(priority: Isolate.immediate),
  );
  switch (answer) {
    case (final SendPort orders, final String remote, final Uint8List seen):
      return SecureConnection(
        MessageChannel.over(_WorkerLink(worker, orders, remote)),
        seen,
      );
    case WrongCertificate():
      throw answer;
    default:
      throw const SocketException('connexion impossible');
  }
}

Future<void> _connect(_Target target) async {
  Uint8List? seen;
  var mismatch = false;
  try {
    final socket = await SecureSocket.connect(
      target.address,
      target.port,
      context: SecurityContext(withTrustedRoots: false)
        ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_3,
      timeout: target.timeout,
      // Toujours appelé : aucun certificat n'est reconnu d'avance. Sans
      // empreinte attendue, l'identité reste à confirmer par le code.
      onBadCertificate: (certificate) {
        final fingerprint = seen = certificateFingerprint(certificate.der);
        final expected = target.expected;
        mismatch =
            expected != null && !constantTimeEquals(expected, fingerprint);
        return !mismatch;
      },
    );
    final (orders, remote) = _host(socket);
    target.reply.send((orders, remote, seen!));
  } on Object {
    target.reply.send(mismatch ? const WrongCertificate() : null);
  }
}

/// Port ouvert aux appareils du réseau local.
class SecureListener {
  SecureListener._(this._worker, this._orders, this.port, this._events);

  /// Prend le premier port libre de [ports], ou n'importe lequel.
  static Future<SecureListener> bind(
    DeviceIdentity identity, {
    required InternetAddress address,
    required List<int> ports,
  }) async {
    final events = ReceivePort();
    final worker = await Isolate.spawn(
      _listen,
      (
        events: events.sendPort,
        identity: identity.serialize(),
        address: address.address,
        ports: ports,
      ),
      onExit: events.sendPort,
      debugName: 'écoute',
    );
    final stream = StreamIterator<Object?>(events);
    if (await stream.moveNext()) {
      if (stream.current case (final SendPort orders, final int port)) {
        return SecureListener._(worker, orders, port, stream);
      }
    }
    events.close();
    throw const SocketException('écoute impossible');
  }

  final Isolate _worker;
  final SendPort _orders;
  final StreamIterator<Object?> _events;
  final int port;

  Future<void> listen(void Function(MessageChannel channel) accept) async {
    while (await _events.moveNext()) {
      switch (_events.current) {
        case (final SendPort orders, final String remote):
          accept(MessageChannel.over(_WorkerLink(_worker, orders, remote)));
        default:
          await _events.cancel();
          return;
      }
    }
  }

  /// N'accepte plus personne. Les connexions ouvertes continuent, et la
  /// dernière fermée libère tout.
  void close() => _orders.send(_Order.stop);
}

typedef _Listening = ({
  SendPort events,
  String identity,
  String address,
  List<int> ports,
});

Future<void> _listen(_Listening setup) async {
  final context = DeviceIdentity.deserialize(setup.identity).serverContext();
  SecureServerSocket? found;
  for (final port in [...setup.ports, 0]) {
    try {
      found = await SecureServerSocket.bind(
        InternetAddress(setup.address),
        port,
        context,
      );
      break;
    } on SocketException {
      // Déjà pris, par exemple par une autre application.
    }
  }
  if (found == null) return;
  final server = found;
  final orders = ReceivePort();
  orders.listen((_) async {
    orders.close();
    await server.close();
  });
  setup.events.send((orders.sendPort, server.port));
  // Un échec TLS concerne une seule connexion : le service continue.
  server.listen((socket) {
    try {
      setup.events.send(_host(socket));
    } on Object {
      // Repartie aussitôt.
      socket.destroy();
    }
  }, onError: (_) {});
}

/// Fait vivre [socket] dans cet isolat. Rend de quoi lui donner des ordres.
(SendPort, String) _host(Socket socket) {
  final frames = FrameSocket(socket);
  // Avant tout, car une connexion déjà coupée n'a plus d'adresse.
  final remote = frames.remoteAddress;
  final orders = ReceivePort();
  SendPort? events;
  orders.listen((order) async {
    switch (order) {
      case final SendPort port:
        events = port;
        frames.open(_ToOwner(port));
      case final int count:
        frames.request(count);
      case (final int kind, final TransferableTypedData body):
        frames.write(kind, body.materialize().asUint8List());
      case _Order.trust:
        frames.trust();
      case _Order.close:
        await frames.close();
        orders.close();
        events?.send(_Order.close);
    }
  });
  return (orders.sendPort, remote);
}

class _ToOwner implements FrameEvents<List<Uint8List>> {
  const _ToOwner(this._port);

  final SendPort _port;

  @override
  void onFrame(int kind, List<Uint8List> body) =>
      _port.send((kind, TransferableTypedData.fromList(body)));

  @override
  void onSent() => _port.send(true);

  @override
  void onWriteFailure() => _port.send(false);

  @override
  void onFailure(ChannelException error) => _port.send(error);
}

/// Côté affichage d'une connexion hébergée ailleurs.
class _WorkerLink implements FrameLink {
  _WorkerLink(this._worker, this._orders, this.remoteAddress) {
    _port = RawReceivePort(_receive);
    _worker.addOnExitListener(_port.sendPort);
  }

  final Isolate _worker;
  final SendPort _orders;
  late final RawReceivePort _port;
  final _closed = Completer<void>();
  late final FrameEvents<Uint8List> _events;

  @override
  final String remoteAddress;

  @override
  void open(FrameEvents<Uint8List> events) {
    _events = events;
    _orders.send(_port.sendPort);
  }

  void _receive(Object? event) {
    switch (event) {
      case (final int kind, final TransferableTypedData body):
        _events.onFrame(kind, body.materialize().asUint8List());
      case true:
        _events.onSent();
      case false:
        _events.onWriteFailure();
      case final ChannelException error:
        _events.onFailure(error);
      // Fermée comme demandé, ou isolat disparu.
      case _Order() || null:
        if (_closed.isCompleted) return;
        _port.close();
        _worker.removeOnExitListener(_port.sendPort);
        _closed.complete();
        _events.onFailure(const ConnectionLost());
    }
  }

  @override
  void trust() => _orders.send(_Order.trust);

  @override
  void request(int count) => _orders.send(count);

  @override
  void write(int kind, Uint8List body) =>
      _orders.send((kind, TransferableTypedData.fromList([body])));

  @override
  Future<void> close() {
    if (!_closed.isCompleted) _orders.send(_Order.close);
    return _closed.future;
  }
}
