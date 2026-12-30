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
import 'code_exchange.dart';
import 'pairing_models.dart';

/// Reçoit une session dont l'identité est prouvée. C'est à lui de refuser un
/// appareil non associé. La connexion est fermée quand il se termine.
typedef TransferHandler = Future<void> Function(
  MessageChannel channel,
  PairedDevice peer,
);

/// Reçoit une session de groupe. [knows] dit si l'autre appareil a prouvé qu'il
/// connaît le secret d'un code affiché ici.
typedef GroupHandler = Future<void> Function(
  MessageChannel channel,
  PairedDevice peer,
  bool Function(List<int> secret) knows,
);

/// Côté visible de l'association : répond aux appareils du réseau local.
class PairingServer {
  PairingServer._(
    this._socket,
    this._local,
    this._now,
    this._onTransfer,
    this._onGroup,
  );

  static Future<PairingServer> start(
    LocalDevice local, {
    InternetAddress? address,
    DateTime Function() now = DateTime.now,
    TransferHandler? onTransfer,
    GroupHandler? onGroup,
    List<int> preferredPorts = const [],
  }) async {
    Future<SecureServerSocket> bind(int port) => SecureServerSocket.bind(
      address ?? InternetAddress.anyIPv4,
      port,
      local.identity.serverContext(),
    );
    SecureServerSocket? found;
    for (final port in preferredPorts) {
      try {
        found = await bind(port);
        break;
      } on SocketException {
        // Déjà pris, par exemple par une autre application.
      }
    }
    final socket = found ?? await bind(0);
    final server = PairingServer._(socket, local, now, onTransfer, onGroup);
    server.renewInvitation();
    // Un échec TLS concerne une seule connexion : le service continue.
    socket.listen(server._accept, onError: (_) {});
    return server;
  }

  /// Port propre à cet appareil, le même à chaque ouverture : un appareil déjà
  /// associé le retrouve sans recherche, et un transfert interrompu reprend.
  static int usualPort(List<int> fingerprint) =>
      49152 + (fingerprint[2] * 256 + fingerprint[3]) % 16384;

  /// Assez pour tout un groupe qui scanne le même code au même moment.
  static const _maxConnections = 24;

  final SecureServerSocket _socket;
  final LocalDevice _local;
  final DateTime Function() _now;
  final TransferHandler? _onTransfer;
  final GroupHandler? _onGroup;
  final _channels = <MessageChannel>{};
  final _codes = StreamController<PendingCode>.broadcast();
  final _paired = StreamController<PairedDevice>.broadcast();
  final _ended = StreamController<PairingFailure>.broadcast();
  PendingCode? _pending;
  bool _asking = false;

  late PairingInvitation invitation;

  int get port => _socket.port;

  /// Code que la personne doit taper.
  Stream<PendingCode> get codes => _codes.stream;
  Stream<PairedDevice> get paired => _paired.stream;

  /// Saisie terminée sans association.
  Stream<PairingFailure> get codeFailures => _ended.stream;

  void renewInvitation() => invitation = PairingInvitation(now: _now());

  QrPayload qrPayload(List<String> addresses, {WifiAccess? wifi}) => QrPayload(
    wifi: wifi,
    addresses: addresses,
    port: port,
    fingerprint: _local.identity.fingerprint,
    secret: invitation.secret,
  );

  Future<void> close() async {
    _pending?.cancel();
    await _socket.close();
    await Future.wait([
      for (final channel in {..._channels}) channel.close(),
    ]);
    await _codes.close();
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
      await _serve(channel, socket.remoteAddress.address);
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

  Future<void> _serve(MessageChannel channel, String address) async {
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
      case ConnectionMode.saisie:
        await _askCode(channel, transcript, peer);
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
      case ConnectionMode.groupe:
        final handle = _onGroup;
        if (handle == null) {
          throw const PairingException(PairingFailure.refused);
        }
        final mac = proof['mac'] == null ? null : _decode(proof['mac']);
        channel.trustPeer();
        return handle(
          channel,
          PairedDevice(
            device: peer,
            fingerprint: fingerprint,
            route: (address, usualPort(fingerprint)),
          ),
          (secret) =>
              mac != null &&
              constantTimeEquals(transcript.qrProof(secret), mac),
        );
    }
    channel.send({'t': 'paired'});
    if (!_paired.isClosed) {
      _paired.add(PairedDevice(device: peer, fingerprint: fingerprint));
    }
  }

  Future<void> _askCode(
    MessageChannel channel,
    HandshakeTranscript transcript,
    Device peer,
  ) async {
    if (_asking || _codes.isClosed) {
      throw const PairingException(PairingFailure.busy);
    }
    _asking = true;
    try {
      await enterCode(channel, transcript, peer, (pending) {
        _pending = pending;
        if (_codes.isClosed) {
          pending.cancel();
        } else {
          _codes.add(pending);
        }
      });
    } on Object catch (error) {
      if (!_ended.isClosed) {
        _ended.add(
          error is PairingException
              ? error.failure
              : PairingFailure.interrupted,
        );
      }
      rethrow;
    } finally {
      _pending = null;
      _asking = false;
    }
  }

  static Uint8List _decode(Object? value) => base64.decode(value! as String);
}
