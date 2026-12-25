import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';

/// Identité d'un appareil : une clé ECDSA P-256 et son certificat autosigné.
///
/// L'empreinte SHA-256 du certificat identifie l'appareil. La clé privée ne
/// doit ni quitter l'appareil ni apparaître dans un journal.
class DeviceIdentity {
  DeviceIdentity._(this._certificatePem, this._privateKeyPem)
    : certificate = CryptoUtils.getBytesFromPEMString(_certificatePem) {
    fingerprint = certificateFingerprint(certificate);
  }

  /// Le calcul se fait hors du fil d'affichage.
  static Future<DeviceIdentity> generate() async {
    final (certificate, key) = await Isolate.run(_generatePem);
    return DeviceIdentity._(certificate, key);
  }

  factory DeviceIdentity.deserialize(String text) {
    final json = jsonDecode(text) as Map<String, dynamic>;
    return DeviceIdentity._(json['cert'] as String, json['key'] as String);
  }

  static (String, String) _generatePem() {
    final pair = CryptoUtils.generateEcKeyPair(curve: 'prime256v1');
    final privateKey = pair.privateKey as ECPrivateKey;
    final request = X509Utils.generateEccCsrPem(
      {'CN': 'KATCHI'},
      privateKey,
      pair.publicKey as ECPublicKey,
    );
    return (
      X509Utils.generateSelfSignedCertificate(privateKey, request, 3650),
      CryptoUtils.encodeEcPrivateKeyToPem(privateKey),
    );
  }

  final String _certificatePem;
  final String _privateKeyPem;

  /// Certificat au format DER.
  final Uint8List certificate;
  late final Uint8List fingerprint;

  /// À n'écrire que dans le stockage sécurisé du système.
  String serialize() =>
      jsonEncode({'cert': _certificatePem, 'key': _privateKeyPem});

  SecurityContext serverContext() => SecurityContext(withTrustedRoots: false)
    ..useCertificateChainBytes(utf8.encode(_certificatePem))
    ..usePrivateKeyBytes(utf8.encode(_privateKeyPem))
    ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_3;

  Uint8List sign(Uint8List message) {
    final signature = CryptoUtils.ecSign(
      CryptoUtils.ecPrivateKeyFromPem(_privateKeyPem),
      message,
      algorithmName: 'SHA-256/ECDSA',
    );
    return base64.decode(CryptoUtils.ecSignatureToBase64(signature));
  }

  @override
  String toString() => 'DeviceIdentity(${fingerprintId(fingerprint)})';
}

Uint8List certificateFingerprint(List<int> certificate) =>
    Uint8List.fromList(sha256.convert(certificate).bytes);

String fingerprintId(List<int> fingerprint) =>
    fingerprint.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Vérifie [signature] avec la clé publique de [certificate]. Toute donnée
/// malformée compte comme une signature fausse.
bool verifySignature({
  required Uint8List certificate,
  required Uint8List message,
  required Uint8List signature,
}) {
  try {
    final pem =
        '-----BEGIN CERTIFICATE-----\n'
        '${base64.encode(certificate)}\n'
        '-----END CERTIFICATE-----';
    final info = X509Utils.x509CertificateFromPem(pem)
        .tbsCertificate!
        .subjectPublicKeyInfo;
    return CryptoUtils.ecVerify(
      CryptoUtils.ecPublicKeyFromDerBytes(
        Uint8List.fromList(HexUtils.decode(info.bytes!)),
      ),
      message,
      CryptoUtils.ecSignatureFromDerBytes(signature),
      algorithm: 'SHA-256/ECDSA',
    );
  } on Object {
    return false;
  }
}
