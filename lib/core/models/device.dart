enum DevicePlatform {
  android('Android'),
  ios('iOS'),
  windows('Windows'),
  macos('macOS');

  const DevicePlatform(this.label);

  final String label;

  bool get isMobile => this == android || this == ios;
}

/// Appareil dont la présence a été réellement constatée sur le réseau local.
class Device {
  const Device({required this.id, required this.name, required this.platform});

  final String id;
  final String name;
  final DevicePlatform platform;
}

class TrustedDevice {
  const TrustedDevice({
    required this.device,
    required this.since,
    this.auto = false,
  });

  final Device device;
  final DateTime since;

  /// Vrai si ses envois arrivent sans demander.
  final bool auto;
}
