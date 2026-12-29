import 'dart:io';

import '../core/name_parts.dart';
import 'wifi_access.dart';

export 'wifi_access.dart';

/// Wi-Fi qu'un téléphone crée pour KATCHI.
///
/// Son nom porte un numéro, d'où se déduit le mot de passe : un autre KATCHI
/// le reconnaît et le rejoint sans rien demander, et une personne le retient.
/// Ce Wi-Fi ne protège donc rien à lui seul, comme celui d'un café. La
/// protection vient de la connexion chiffrée et du code tapé.
class KatchiWifi {
  const KatchiWifi._({required this.ssid, required this.code, this.owner});

  factory KatchiWifi.of({
    required List<int> fingerprint,
    required String name,
  }) {
    final code = codeOf(fingerprint);
    final owner = _plain(splitDeviceName(name).title);
    return KatchiWifi._(
      ssid: owner.isEmpty ? '$_start$code' : '$_start$code-$owner',
      code: code,
      owner: owner.isEmpty ? null : owner,
    );
  }

  /// Nul si [ssid] n'est pas celui d'un KATCHI. Il vient de l'extérieur.
  static KatchiWifi? parse(String ssid) {
    final match = _pattern.firstMatch(ssid);
    if (match == null) return null;
    final owner = match.group(2)?.trim();
    return KatchiWifi._(
      ssid: ssid,
      code: match.group(1)!,
      owner: owner == null || owner.isEmpty ? null : owner,
    );
  }

  /// Numéro du Wi-Fi d'un appareil, toujours le même : un ordinateur qui l'a
  /// déjà rejoint le retrouve.
  static String codeOf(List<int> fingerprint) =>
      '${1000 + (fingerprint[4] * 256 + fingerprint[5]) % 9000}';

  /// Comme [codeOf], depuis l'identifiant d'un appareil retenu.
  static String? codeOfId(String id) {
    if (id.length < 12) return null;
    final high = int.tryParse(id.substring(8, 10), radix: 16);
    final low = int.tryParse(id.substring(10, 12), radix: 16);
    return high == null || low == null ? null : codeOf([0, 0, 0, 0, high, low]);
  }

  // « DIRECT-xy » est imposé par la norme Wi-Fi Direct.
  static const _start = 'DIRECT-KA-KATCHI-';
  static final _pattern = RegExp(
    r'^DIRECT-KA-KATCHI-(\d{4})(?:-([ -~]{1,10}))?$',
  );

  /// Un nom de Wi-Fi tient en 32 octets, sans accents pour être lu partout.
  static String _plain(String name) {
    const from = 'àâäáãéèêëíîïìóôöòõúùûüçñÀÂÄÁÃÉÈÊËÍÎÏÌÓÔÖÒÕÚÙÛÜÇÑ’';
    const to = "aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN'";
    final text = StringBuffer();
    for (final letter in name.split('')) {
      final i = from.indexOf(letter);
      final plain = i < 0 ? letter : to[i];
      if (RegExp(r"^[A-Za-z0-9 '.-]$").hasMatch(plain)) text.write(plain);
    }
    final clean = text.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length <= 10 ? clean : clean.substring(0, 10).trim();
  }

  final String ssid;
  final String code;
  final String? owner;

  /// Nom court, celui que les écrans montrent des deux côtés.
  String get title => 'KATCHI $code';

  WifiAccess get access => WifiAccess(ssid: ssid, passphrase: 'katchi$code');

  @override
  bool operator ==(Object other) => other is KatchiWifi && other.ssid == ssid;

  @override
  int get hashCode => ssid.hashCode;
}

/// Adresses du réseau d'un Wi-Fi KATCHI. Android les fixe toujours ainsi, ce
/// qui évite de compter sur la recherche habituelle, que certains téléphones
/// ne font pas passer par ce réseau.
class GroupNetwork {
  const GroupNetwork({this.prefix = '192.168.49.', this.port = 47827});

  final String prefix;

  /// Port commun à tous les KATCHI de ce réseau.
  final int port;

  /// Le téléphone qui a créé le Wi-Fi.
  String get gateway => '${prefix}1';

  bool contains(String address) => address.startsWith(prefix);

  /// Appareils de ce réseau qui écoutent sur [port].
  Future<List<String>> neighbours() async {
    final answers = await Future.wait([
      for (var i = 2; i < 255; i++) _answers('$prefix$i'),
    ]);
    return answers.nonNulls.toList();
  }

  Future<String?> _answers(String address) async {
    try {
      final socket = await Socket.connect(
        address,
        port,
        timeout: const Duration(milliseconds: 1500),
      );
      socket.destroy();
      return address;
    } on Object {
      return null;
    }
  }
}
