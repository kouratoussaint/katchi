import 'dart:convert';

/// Nom et mot de passe d'un point d'accès.
class WifiAccess {
  const WifiAccess({
    required this.ssid,
    required this.passphrase,
    this.fast = false,
  });

  final String ssid;
  final String passphrase;

  /// Vrai pour un Wi-Fi créé ici en 5 GHz : bien plus rapide, mais invisible
  /// pour un appareil ancien.
  final bool fast;

  /// Limites de la norme Wi-Fi. Un QR Code vient de l'extérieur.
  bool get isValid {
    final name = utf8.encode(ssid).length;
    return name > 0 &&
        name <= 32 &&
        passphrase.length >= 8 &&
        passphrase.length <= 63 &&
        !'$ssid$passphrase'.contains(RegExp(r'[\x00-\x1F\x7F]'));
  }
}
