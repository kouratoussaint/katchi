import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 2 : trames typées et transfert de fichiers. 3 : pause et reprise.
const protocolVersion = 3;

final _random = Random.secure();

Uint8List secureRandomBytes(int length) => Uint8List.fromList(
  List.generate(length, (_) => _random.nextInt(256), growable: false),
);

/// Compare sans révéler, par la durée du calcul, où se trouve la différence.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var difference = 0;
  for (var i = 0; i < a.length; i++) {
    difference |= a[i] ^ b[i];
  }
  return difference == 0;
}

/// Valeurs propres à une connexion. Signatures, preuves et codes en dépendent
/// toutes : aucune ne peut servir sur une autre connexion.
class HandshakeTranscript {
  HandshakeTranscript({
    required this.serverFingerprint,
    required this.clientFingerprint,
    required this.serverNonce,
    required this.clientNonce,
  }) {
    // Longueurs fixes : deux jeux de valeurs différents ne peuvent pas donner
    // la même suite d'octets.
    for (final part in _parts) {
      if (part.length != 32) throw ArgumentError('longueur inattendue');
    }
  }

  final List<int> serverFingerprint;
  final List<int> clientFingerprint;
  final List<int> serverNonce;
  final List<int> clientNonce;

  List<List<int>> get _parts => [
    serverFingerprint,
    clientFingerprint,
    serverNonce,
    clientNonce,
  ];

  Uint8List _bytes(String purpose) => Uint8List.fromList([
    ...utf8.encode('KATCHI-$protocolVersion $purpose\x00'),
    for (final part in _parts) ...part,
  ]);

  /// Message signé par l'appareil qui se connecte.
  Uint8List clientProof(String mode) => _bytes('client $mode');

  /// Preuve de connaissance du secret contenu dans le QR Code.
  List<int> qrProof(List<int> secret) =>
      Hmac(sha256, secret).convert(_bytes('qr')).bytes;

  /// Un bit du code tapé, lié à cette connexion et à celui qui le prouve.
  List<int> codeRound(String role, int round, int bit) => [
    ..._bytes('saisie $role'),
    round,
    bit,
  ];
}

/// Code à six chiffres, imprévisible et valable une seule fois.
String randomCode() => _random.nextInt(1000000).toString().padLeft(6, '0');

/// Engagement sur un nombre aléatoire avant de le révéler.
List<int> commitment(List<int> nonce) => sha256.convert(nonce).bytes;
