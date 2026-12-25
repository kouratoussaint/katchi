import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/models/device.dart';
import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import '../local_network.dart';
import '../transport/message_channel.dart';
import 'pairing_exchange.dart';
import 'pairing_models.dart';

/// Appareil joint avec succès, à une adresse donnée.
class ReachableDevice {
  const ReachableDevice({
    required this.device,
    required this.fingerprint,
    required this.address,
    required this.port,
  });

  final Device device;
  final Uint8List fingerprint;
  final String address;
  final int port;
}

/// Côté qui se connecte : test de présence et association.
class PairingClient {
  const PairingClient();

  static const _connectTimeout = Duration(seconds: 4);

  /// Prouve qu'un appareil KATCHI répond à cette adresse.
  Future<ReachableDevice> probe(String address, int port) async {
    final connection = await _connect(address, port);
    try {
      return connection.peer;
    } finally {
      await connection.channel.close();
    }
  }

  Future<PairedDevice> pairWithQr(LocalDevice local, QrPayload payload) async {
    PairingException? failure;
    for (final address in payload.addresses) {
      final _Connection connection;
      try {
        connection = await _connect(
          address,
          payload.port,
          expected: payload.fingerprint,
        );
      } on PairingException catch (error) {
        // Une identité fausse prime sur une adresse muette.
        if (failure?.failure != PairingFailure.wrongIdentity) failure = error;
        continue;
      }
      return _pair(
        local,
        connection,
        ConnectionMode.qr,
        secret: payload.secret,
      );
    }
    throw failure ?? const PairingException(PairingFailure.unreachable);
  }

  /// [expected] est l'empreinte vue lors du test de présence, s'il y en a eu un.
  Future<PairedDevice> pairWithCode(
    LocalDevice local, {
    required String address,
    required int port,
    required void Function(PendingComparison) onComparison,
    List<int>? expected,
  }) async => _pair(
    local,
    await _connect(address, port, expected: expected),
    ConnectionMode.code,
    onComparison: onComparison,
  );

  /// Ouvre une session de transfert avec un appareil déjà associé. L'autre
  /// appareil peut encore la refuser par son premier message.
  Future<MessageChannel> openTransfer(
    LocalDevice local, {
    required String address,
    required int port,
    required List<int> expected,
  }) async {
    final connection = await _connect(address, port, expected: expected);
    try {
      await _prove(local, connection, ConnectionMode.transfer);
      return connection.channel..trustPeer();
    } on Object catch (error) {
      await connection.channel.close();
      throw _translate(error, otherwise: PairingFailure.interrupted);
    }
  }

  Future<_Connection> _connect(
    String address,
    int port, {
    List<int>? expected,
  }) async {
    if (!isLocalAddress(address) || !isValidPort(port)) {
      throw const PairingException(PairingFailure.unreachable);
    }
    Uint8List? fingerprint;
    var mismatch = false;
    final SecureSocket socket;
    try {
      socket = await SecureSocket.connect(
        address,
        port,
        context: SecurityContext(withTrustedRoots: false)
          ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_3,
        timeout: _connectTimeout,
        // Toujours appelé : aucun certificat n'est reconnu d'avance. Sans
        // empreinte attendue, l'identité reste à confirmer par le code.
        onBadCertificate: (certificate) {
          final seen = certificateFingerprint(certificate.der);
          fingerprint = seen;
          if (expected == null) return true;
          mismatch = !constantTimeEquals(expected, seen);
          return !mismatch;
        },
      ).timeout(_connectTimeout * 2);
    } on Object {
      throw PairingException(
        mismatch ? PairingFailure.wrongIdentity : PairingFailure.unreachable,
      );
    }
    final channel = MessageChannel(socket);
    try {
      final hello = await channel.receive(timeout: _connectTimeout);
      if (hello['t'] != 'hello' || hello['v'] != protocolVersion) {
        throw const PairingException(PairingFailure.incompatible);
      }
      return _Connection(
        channel: channel,
        commit: _decode(hello['commit']),
        peer: ReachableDevice(
          device: parsePeer(hello, fingerprint!),
          fingerprint: fingerprint!,
          address: address,
          port: port,
        ),
      );
    } on Object catch (error) {
      await channel.close();
      throw _translate(error, otherwise: PairingFailure.unreachable);
    }
  }

  Future<PairedDevice> _pair(
    LocalDevice local,
    _Connection connection,
    ConnectionMode mode, {
    List<int>? secret,
    void Function(PendingComparison)? onComparison,
  }) async {
    final _Connection(:channel, :peer) = connection;
    try {
      final transcript = await _prove(local, connection, mode, secret: secret);
      if (mode == ConnectionMode.code) {
        await _expect(channel, 'compare');
        final pending = PendingComparison(
          code: transcript.comparisonCode,
          peer: peer.device,
        );
        onComparison!(pending);
        if (!await agreeOnCode(channel, pending.decision)) {
          throw const PairingException(PairingFailure.refused);
        }
      }
      await _expect(channel, 'paired');
      return PairedDevice(
        device: peer.device,
        fingerprint: peer.fingerprint,
        route: (peer.address, peer.port),
      );
    } on Object catch (error) {
      throw _translate(error, otherwise: PairingFailure.interrupted);
    } finally {
      await channel.close();
    }
  }

  /// Prouve l'identité de cet appareil, après avoir contrôlé l'engagement de
  /// l'autre.
  Future<HandshakeTranscript> _prove(
    LocalDevice local,
    _Connection connection,
    ConnectionMode mode, {
    List<int>? secret,
  }) async {
    final _Connection(:channel, :peer) = connection;
    final nonce = secureRandomBytes(32);
    channel.send({
      't': 'hello',
      'v': protocolVersion,
      'mode': mode.name,
      'cert': base64.encode(local.identity.certificate),
      'nonce': base64.encode(nonce),
      ...local.describe(),
    });
    final reveal = await _expect(channel, 'reveal');
    final serverNonce = _decode(reveal['nonce']);
    if (!constantTimeEquals(commitment(serverNonce), connection.commit)) {
      throw const PairingException(PairingFailure.wrongIdentity);
    }
    final transcript = HandshakeTranscript(
      serverFingerprint: peer.fingerprint,
      clientFingerprint: local.identity.fingerprint,
      serverNonce: serverNonce,
      clientNonce: nonce,
    );
    channel.send({
      't': 'proof',
      'sig': base64.encode(
        local.identity.sign(transcript.clientProof(mode.name)),
      ),
      if (secret != null) 'mac': base64.encode(transcript.qrProof(secret)),
    });
    return transcript;
  }

  static Future<Map<String, Object?>> _expect(
    MessageChannel channel,
    String type,
  ) async {
    final message = await channel.receive();
    if (message['t'] == type) return message;
    if (message['t'] == 'error') {
      throw PairingException(
        PairingFailure.values.asNameMap()[message['code']] ??
            PairingFailure.interrupted,
      );
    }
    throw const PairingException(PairingFailure.incompatible);
  }

  static PairingException _translate(
    Object error, {
    required PairingFailure otherwise,
  }) => switch (error) {
    PairingException() => error,
    ChannelException(reason: oldVersion) => const PairingException(
      PairingFailure.incompatible,
    ),
    _ => PairingException(otherwise),
  };

  static Uint8List _decode(Object? value) => base64.decode(value! as String);
}

class _Connection {
  const _Connection({
    required this.channel,
    required this.commit,
    required this.peer,
  });

  final MessageChannel channel;
  final Uint8List commit;
  final ReachableDevice peer;
}
