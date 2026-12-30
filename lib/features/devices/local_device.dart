import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_models.dart';
import '../../security/device_identity.dart';
import '../../security/secret_store.dart';

const _identityKey = 'katchi.identity.v1';
const _nameKey = 'katchi.device_name.v1';

/// Identité de cet appareil, créée au premier besoin puis conservée.
class LocalDeviceController extends AsyncNotifier<LocalDevice> {
  /// Faux si le système n'a pas pu garder la clé : elle changera alors à la
  /// prochaine ouverture.
  bool persisted = true;

  /// Vrai si la personne a déjà choisi son nom.
  bool isNamed = false;

  SecretStore get _store => ref.read(secretStoreProvider);

  @override
  Future<LocalDevice> build() async {
    final platform = ref.watch(devicePlatformProvider);
    final systemName = await ref.watch(systemDeviceNameProvider.future);
    final identity = await _loadIdentity();
    String? savedName;
    try {
      savedName = await _store.read(_nameKey);
      isNamed = savedName != null;
    } on Object {
      persisted = false;
    }
    return LocalDevice(
      identity: identity,
      platform: platform,
      name:
          cleanDeviceName(savedName ?? '') ??
          defaultDeviceName(systemName, platform, identity.fingerprint),
    );
  }

  Future<DeviceIdentity> _loadIdentity() async {
    try {
      final saved = await _store.read(_identityKey);
      if (saved != null) return DeviceIdentity.deserialize(saved);
    } on Object {
      // Illisible ou trousseau fermé : on repart d'une identité neuve.
    }
    final identity = await DeviceIdentity.generate();
    try {
      await _store.write(_identityKey, identity.serialize());
    } on Object {
      persisted = false;
    }
    return identity;
  }

  Future<void> rename(String raw) async {
    final name = cleanDeviceName(raw);
    if (name == null) return;
    isNamed = true;
    final current = await future;
    state = AsyncData(
      LocalDevice(
        identity: current.identity,
        platform: current.platform,
        name: name,
      ),
    );
    try {
      await _store.write(_nameKey, name);
    } on Object {
      persisted = false;
    }
  }
}

final localDeviceProvider =
    AsyncNotifierProvider<LocalDeviceController, LocalDevice>(
      LocalDeviceController.new,
    );

/// Nom affiché aux autres appareils, nul pendant le chargement.
final deviceNameProvider = Provider<String?>(
  (ref) => ref.watch(localDeviceProvider).value?.name,
);

/// Nom du système s'il est parlant, sinon un nom court et distinct.
String defaultDeviceName(
  String systemName,
  DevicePlatform platform,
  List<int> fingerprint,
) {
  final name = cleanDeviceName(systemName);
  final generic =
      name == null ||
      const {'localhost', 'android', 'unknown'}.contains(name.toLowerCase()) ||
      RegExp(r'^[\d. ]+$').hasMatch(name);
  if (!generic) return name;
  final number = 100 + (fingerprint[0] * 256 + fingerprint[1]) % 900;
  return '${platform.label} $number';
}
