import 'dart:io';

/// Adresses de cet appareil sur ses réseaux locaux.
abstract interface class LocalNetwork {
  Future<List<String>> addresses();
}

class SystemLocalNetwork implements LocalNetwork {
  const SystemLocalNetwork();

  // Réseau mobile et VPN : ce ne sont pas des réseaux locaux.
  static final _excluded = RegExp(
    r'^(rmnet|ccmni|pdp_ip|utun|tun|tap|ppp|ipsec|wwan|clat|v4-rmnet)',
    caseSensitive: false,
  );

  @override
  Future<List<String>> addresses() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    return [
      for (final interface in interfaces)
        if (!_excluded.hasMatch(interface.name))
          for (final address in interface.addresses)
            if (!address.isLoopback && isLocalAddress(address.address))
              address.address,
    ];
  }
}

/// Vrai pour une adresse IPv4 privée. KATCHI ne contacte rien d'autre : un QR
/// Code ou une saisie ne peut pas diriger l'application vers Internet.
bool isLocalAddress(String text) {
  final address = InternetAddress.tryParse(text);
  if (address == null || address.type != InternetAddressType.IPv4) {
    return false;
  }
  final [a, b, _, _] = address.rawAddress;
  return switch (a) {
    10 || 127 => true,
    172 => b >= 16 && b < 32,
    192 => b == 168,
    169 => b == 254,
    _ => false,
  };
}
