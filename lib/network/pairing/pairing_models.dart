import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../core/models/device.dart';
import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import '../local_network.dart';
import '../wifi_access.dart';

/// Ce que cet appareil annonce de lui-même.
class LocalDevice {
  const LocalDevice({
    required this.identity,
    required this.name,
    required this.platform,
  });

  final DeviceIdentity identity;
  final String name;
  final DevicePlatform platform;

  Map<String, Object?> describe() => {'name': name, 'platform': platform.name};
}

/// Appareil dont l'empreinte a été vérifiée par QR Code ou par code tapé.
class PairedDevice {
  const PairedDevice({
    required this.device,
    required this.fingerprint,
    this.route,
  });

  final Device device;
  final Uint8List fingerprint;

  /// Adresse et port utilisés pour s'associer, si la connexion partait d'ici.
  final (String, int)? route;
}

enum PairingFailure {
  unreachable(
    'Je n’arrive pas à joindre cet appareil. Il doit être sur le même Wi-Fi, '
    'avec KATCHI ouvert sur Recevoir.',
  ),
  invalidQr('Ce code ne vient pas de KATCHI.'),
  qrExpired('Ce code a déjà servi. Scannez celui affiché maintenant.'),
  wrongIdentity(
    'Ce n’est pas l’appareil qui affichait ce code. J’ai tout arrêté, par '
    'prudence.',
  ),
  refused('La demande a été refusée, ou est restée sans réponse.'),
  wrongCode('Le code a été mal tapé trois fois. Recommencez au calme.'),
  groupFull('Ce groupe est complet : 20 appareils au plus.'),
  busy('Votre proche répond déjà à quelqu’un. Essayez dans un instant.'),
  incompatible('Mettez KATCHI à jour sur les deux appareils, puis réessayez.'),
  interrupted('La liaison s’est coupée. Essayez encore.');

  const PairingFailure(this.message);

  final String message;
}

class PairingException implements Exception {
  const PairingException(this.failure);

  final PairingFailure failure;

  @override
  String toString() => 'PairingException(${failure.name})';
}

/// Code à dicter ou à taper, en attente de la personne.
class PendingCode {
  PendingCode({required this.peer, this.code, this.retry = false});

  final Device peer;

  /// Code à montrer. Nul si c'est ici qu'il faut le taper.
  final String? code;

  /// Vrai si le code précédent a été mal tapé.
  final bool retry;

  final _answer = Completer<String?>();

  /// Code tapé, ou nul si la personne renonce.
  Future<String?> get answer => _answer.future;

  void enter(String code) {
    if (!_answer.isCompleted) _answer.complete(code);
  }

  void cancel() {
    if (!_answer.isCompleted) _answer.complete(null);
  }
}

/// Secret à usage unique contenu dans un QR Code.
class PairingInvitation {
  PairingInvitation({required DateTime now, List<int>? secret})
    : secret = secret ?? secureRandomBytes(16),
      expiresAt = now.add(lifetime);

  static const lifetime = Duration(minutes: 2);
  static const maxFailures = 5;

  final List<int> secret;
  final DateTime expiresAt;
  int _failures = 0;
  bool _used = false;

  bool isValid(DateTime now) =>
      !_used && _failures < maxFailures && now.isBefore(expiresAt);

  /// Consomme l'invitation si la preuve est juste.
  bool redeem(List<int> proof, HandshakeTranscript transcript, DateTime now) {
    if (!isValid(now)) return false;
    if (!constantTimeEquals(transcript.qrProof(secret), proof)) {
      _failures++;
      return false;
    }
    return _used = true;
  }
}

/// Contenu du QR Code.
class QrPayload {
  const QrPayload({
    required this.addresses,
    required this.port,
    required this.fingerprint,
    required this.secret,
    this.wifi,
    this.group,
  });

  final List<String> addresses;
  final int port;
  final List<int> fingerprint;
  final List<int> secret;

  /// Point d'accès créé par l'appareil qui reçoit, à rejoindre d'abord.
  final WifiAccess? wifi;

  /// Groupe à rejoindre, et son nom. Nul pour relier deux appareils.
  final (String id, String name)? group;

  /// Un KATCHI d'avant les groupes demande alors une mise à jour, au lieu de
  /// prendre ce code pour celui d'un appareil.
  static const _groupVersion = 'g1';

  static bool isGroup(String text) =>
      Uri.tryParse(text.trim())?.queryParameters['v'] == _groupVersion;

  String encode() => Uri(
    scheme: 'katchi',
    host: 'pair',
    queryParameters: {
      'v': group == null ? '$protocolVersion' : _groupVersion,
      'a': addresses.join(','),
      'p': '$port',
      'f': base64Url.encode(fingerprint),
      's': base64Url.encode(secret),
      if (group case (final id, final name)?) ...{'g': id, 'n': name},
      if (wifi case final wifi?) ...{'w': wifi.ssid, 'k': wifi.passphrase},
    },
  ).toString();

  static QrPayload parse(String text) {
    const invalid = PairingException(PairingFailure.invalidQr);
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'katchi' || uri.host != 'pair') {
      throw invalid;
    }
    final query = uri.queryParameters;
    final forGroup = query['v'] == _groupVersion;
    if (query['v'] != '$protocolVersion' && !forGroup) {
      throw const PairingException(PairingFailure.incompatible);
    }
    try {
      final payload = QrPayload(
        addresses: query['a']!.split(','),
        port: int.parse(query['p']!),
        fingerprint: base64Url.decode(query['f']!),
        secret: base64Url.decode(query['s']!),
        group: forGroup
            ? (query['g']!, cleanDeviceName(query['n']!) ?? 'Groupe')
            : null,
        wifi: switch ((query['w'], query['k'])) {
          (final ssid?, final passphrase?) => WifiAccess(
            ssid: ssid,
            passphrase: passphrase,
          ),
          _ => null,
        },
      );
      final valid =
          payload.addresses.length <= 8 &&
          payload.addresses.every(isLocalAddress) &&
          isValidPort(payload.port) &&
          payload.fingerprint.length == 32 &&
          payload.secret.length == 16 &&
          (payload.wifi?.isValid ?? true);
      if (!valid) throw invalid;
      return payload;
    } on PairingException {
      rethrow;
    } on Object {
      throw invalid;
    }
  }
}

bool isValidPort(int port) => port > 0 && port < 65536;

/// Lit la description envoyée par un pair. Le nom vient de l'extérieur : il
/// est nettoyé et raccourci avant tout affichage.
Device parsePeer(Map<String, Object?> json, List<int> fingerprint) {
  final name = json['name'];
  final platform = DevicePlatform.values.asNameMap()[json['platform']];
  if (name is! String || platform == null) {
    throw const PairingException(PairingFailure.incompatible);
  }
  return Device(
    id: fingerprintId(fingerprint),
    name: cleanDeviceName(name) ?? 'Appareil ${platform.label}',
    platform: platform,
  );
}

const maxDeviceNameLength = 40;

/// Retire les caractères invisibles ou de mise en forme. Nul s'il ne reste rien.
String? cleanDeviceName(String raw) {
  final clean = raw
      .replaceAll(RegExp(r'[\p{C}\p{Zl}\p{Zp}]', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (clean.isEmpty) return null;
  final runes = clean.runes;
  return runes.length <= maxDeviceNameLength
      ? clean
      : '${String.fromCharCodes(runes.take(maxDeviceNameLength - 1)).trim()}…';
}
