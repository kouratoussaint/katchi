import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/models/device.dart';
import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import '../local_network.dart';
import '../wifi_access.dart';
import '../transport/message_channel.dart';
import 'pairing_exchange.dart';
import 'pairing_models.dart';

/// Reçoit une session dont l'identité est prouvée. C'est à lui de refuser un
/// appareil non associé. La connexion est fermée quand il se termine.
typedef TransferHandler = Future<void> Function(
  MessageChannel channel,
  PairedDevice peer,
);

/// Côté visible de l'association : répond aux appareils du réseau local.
class PairingServer {
  PairingServer._(this._socket, this._local, this._now, this._onTransfer);

  static Future<PairingServer> start(
    LocalDevice local, {
    InternetAddress? address,
    DateTime Function() now = DateTime.now,
    TransferHandler? onTransfer,
    int preferredPort = 0,
  }) async {
    Future<SecureServerSocket> bind(int port) => SecureServerSocket.bind(
      address ?? InternetAddress.anyIPv4,
      port,
      local.identity.serverContext(),
    );
    SecureServerSocket socket;
    try {
      socket = await bind(preferredPort);
    } on SocketException {
      // Déjà pris, par exemple par une autre application.
      socket = await bind(0);
    }
    final server = PairingServer._(socket, local, now, onTransfer);
    server.renewInvitation();
    // Un échec TLS concerne une seule connexion : le service continue.
    socket.listen(server._accept, onError: (_) {});
    return server;
  }

  /// Port propre à cet appareil, le même à chaque ouverture : un appareil déjà
  /// associé le retrouve sans recherche, et un transfert interrompu reprend.
  static int usualPort(List<int> fingerprint) =>
      49152 + (fingerprint[2] * 256 + fingerprint[3]) % 16384;

  static const _maxConnections = 8;

  final SecureServerSocket _socket;
  final LocalDevice _local;
  final DateTime Function() _now;
  final TransferHandler? _onTransfer;
  final _channels = <MessageChannel>{};
  final _comparisons = StreamController<PendingComparison>.broadcast();
  final _paired = StreamController<PairedDevice>.broadcast();
  final _ended = StreamController<PairingFailure>.broadcast();
  PendingComparison? _pending;

  late PairingInvitation invitation;

  int get port => _socket.port;

  /// Code à montrer à l'utilisateur.
  Stream<PendingComparison> get comparisons => _comparisons.stream;
  Stream<PairedDevice> get paired => _paired.stream;

  /// Comparaison terminée sans association.
  Stream<PairingFailure> get comparisonFailures => _ended.stream;

  void renewInvitation() => invitation = PairingInvitation(now: _now());

  QrPayload qrPayload(List<String> addresses, {WifiAccess? wifi}) => QrPayload(
    wifi: wifi,
    addresses: addresses,
    port: port,
    fingerprint: _local.identity.fingerprint,
    secret: invitation.secret,
  );

  Future<void> close() async {
    _pending?.decide(identical: false);
    await _socket.close();
    await Future.wait([
      for (final channel in {..._channels}) channel.close(),
    ]);
    await _comparisons.close();
    await _paired.close();
    await _ended.close();
  }

  Future<void> _accept(SecureSocket socket) async {
    if (_channels.length >= _maxConnections ||
        !isLocalAddress(socket.remoteAddress.address)) {
      socket.destroy();
      return;
    }
    final channel = MessageChannel(socket);
    _channels.add(channel);
    try {
      await _serve(channel);
    } on PairingException catch (error) {
      try {
        channel.send({'t': 'error', 'code': error.failure.name});
      } on Object {
        // L'autre appareil est déjà parti.
      }
    } on Object {
      // Simple test de présence, coupure ou message invalide.
    } finally {
      _channels.remove(channel);
      await channel.close();
    }
  }

  Future<void> _serve(MessageChannel channel) async {
    final nonce = secureRandomBytes(32);
    channel.send({
      't': 'hello',
      'v': protocolVersion,
      'commit': base64.encode(commitment(nonce)),
      ..._local.describe(),
    });

    final hello = await channel.receive();
    if (hello['v'] != protocolVersion) {
      throw const PairingException(PairingFailure.incompatible);
    }
    final mode = ConnectionMode.values.asNameMap()[hello['mode']];
    if (mode == null) {
      throw const PairingException(PairingFailure.incompatible);
    }
    final certificate = _decode(hello['cert']);
    final fingerprint = certificateFingerprint(certificate);
    final peer = parsePeer(hello, fingerprint);
    final transcript = HandshakeTranscript(
      serverFingerprint: _local.identity.fingerprint,
      clientFingerprint: fingerprint,
      serverNonce: nonce,
      clientNonce: _decode(hello['nonce']),
    );
    channel.send({'t': 'reveal', 'nonce': base64.encode(nonce)});

    final proof = await channel.receive();
    if (!verifySignature(
      certificate: certificate,
      message: transcript.clientProof(mode.name),
      signature: _decode(proof['sig']),
    )) {
      throw const PairingException(PairingFailure.refused);
    }

    switch (mode) {
      case ConnectionMode.qr:
        final mac = _decode(proof['mac']);
        if (!invitation.redeem(mac, transcript, _now())) {
          throw const PairingException(PairingFailure.qrExpired);
        }
      case ConnectionMode.code:
        await _compare(channel, transcript.comparisonCode, peer);
      case ConnectionMode.transfer:
        final handle = _onTransfer;
        if (handle == null) {
          throw const PairingException(PairingFailure.refused);
        }
        channel.trustPeer();
        return handle(
          channel,
          PairedDevice(device: peer, fingerprint: fingerprint),
        );
    }
    channel.send({'t': 'paired'});
    if (!_paired.isClosed) {
      _paired.add(PairedDevice(device: peer, fingerprint: fingerprint));
    }
  }

  Future<void> _compare(
    MessageChannel channel,
    String code,
    Device peer,
  ) async {
    if (_pending != null || _comparisons.isClosed) {
      throw const PairingException(PairingFailure.busy);
    }
    final pending = _pending = PendingComparison(code: code, peer: peer);
    try {
      channel.send({'t': 'compare'});
      _comparisons.add(pending);
      if (!await agreeOnCode(channel, pending.decision)) {
        if (!_ended.isClosed) _ended.add(PairingFailure.refused);
        throw const PairingException(PairingFailure.refused);
      }
    } finally {
      _pending = null;
    }
  }

  static Uint8List _decode(Object? value) => base64.decode(value! as String);
}
