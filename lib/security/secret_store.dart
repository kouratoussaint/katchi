import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Petites valeurs confidentielles gardées par le système d'exploitation.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SystemSecretStore implements SecretStore {
  const SystemSecretStore();

  static const _storage = FlutterSecureStorage(
    // Clé liée à cet appareil : elle n'est pas copiée par une sauvegarde.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    // Le trousseau « data protection » exige une signature Apple. Le trousseau
    // de session fonctionne aussi pour les versions d'essai non signées.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
}
