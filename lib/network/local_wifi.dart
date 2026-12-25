import 'dart:async';

import 'package:flutter/services.dart';

import 'wifi_access.dart';

export 'wifi_access.dart';

enum WifiFailure {
  permission(
    'Android demande une autorisation pour créer ce réseau. KATCHI ne lit '
    'jamais votre position. Si aucune question ne s’affiche, ouvrez les '
    'autorisations de KATCHI dans les réglages du téléphone.',
  ),
  location(
    'Sur cette version d’Android, activez la position dans les réglages '
    'rapides, puis réessayez. KATCHI ne la lit pas.',
  ),
  busy(
    'Un partage de connexion est déjà actif sur ce téléphone. Utilisez-le '
    'directement, ou désactivez-le puis réessayez.',
  ),
  refused('Ce téléphone n’a pas rejoint le réseau de l’autre appareil.'),
  unsupported('Ce système ne permet pas à KATCHI de le faire.'),
  failed(
    'Le téléphone n’a pas pu créer le point d’accès. Activez plutôt le partage '
    'de connexion dans ses réglages.',
  );

  const WifiFailure(this.message);

  final String message;
}

class WifiException implements Exception {
  const WifiException(this.failure);

  final WifiFailure failure;

  @override
  String toString() => 'WifiException(${failure.name})';
}

/// Point d'accès créé ou rejoint par KATCHI. Seul Android le permet à une
/// application ordinaire ; ailleurs, la personne passe par les réglages.
abstract interface class LocalWifi {
  Future<bool> canHost();
  Future<bool> canJoin();
  Future<WifiAccess> host();
  Future<void> stopHosting();
  Future<void> join(WifiAccess access);

  /// Le système a arrêté le point d'accès créé ici.
  Stream<void> get hostingStopped;
}

class SystemLocalWifi implements LocalWifi {
  SystemLocalWifi() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hostingStopped') _stopped.add(null);
    });
  }

  static const _channel = MethodChannel('katchi/wifi');
  final _stopped = StreamController<void>.broadcast();

  @override
  Stream<void> get hostingStopped => _stopped.stream;

  @override
  Future<bool> canHost() => _can('canHost');

  @override
  Future<bool> canJoin() => _can('canJoin');

  static Future<bool> _can(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<WifiAccess> host() async {
    final answer = await _call<Map<Object?, Object?>>('host');
    return WifiAccess(
      ssid: answer!['ssid']! as String,
      passphrase: answer['passphrase']! as String,
    );
  }

  @override
  Future<void> stopHosting() => _call<void>('stopHosting');

  @override
  Future<void> join(WifiAccess access) => _call<void>('join', {
    'ssid': access.ssid,
    'passphrase': access.passphrase,
  });

  static Future<T?> _call<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (error) {
      throw WifiException(
        WifiFailure.values.asNameMap()[error.code] ?? WifiFailure.failed,
      );
    } on MissingPluginException {
      throw const WifiException(WifiFailure.unsupported);
    }
  }
}
