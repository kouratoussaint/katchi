import 'dart:async';

import 'package:flutter/services.dart';

import 'wifi_access.dart';

export 'wifi_access.dart';

enum WifiFailure {
  permission(
    'Android demande votre accord pour créer un Wi-Fi. KATCHI ne lit jamais '
    'votre position. Si aucune question ne s’affiche, donnez l’accord dans '
    'les réglages du téléphone.',
  ),
  location(
    'Sur ce téléphone, allumez la position dans les réglages rapides, puis '
    'réessayez. KATCHI ne la lit pas.',
  ),
  busy(
    'Le partage de connexion est déjà allumé. Utilisez-le, ou éteignez-le '
    'puis réessayez.',
  ),
  refused('Je n’ai pas pu rejoindre ce Wi-Fi.'),
  notFound('Ce Wi-Fi n’est plus là. Votre proche a gardé KATCHI ouvert\u00A0?'),
  unsupported('Cet appareil ne le permet pas.'),
  failed(
    'Le Wi-Fi KATCHI n’a pas démarré. Allumez plutôt le partage de connexion '
    'dans les réglages du téléphone.',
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

/// Ce que le système laisse KATCHI voir des Wi-Fi proches.
enum WifiSight {
  /// Pas de carte Wi-Fi, ou système qui ne le permet pas.
  unsupported,

  /// Le système posera une question à la personne.
  ask,
  denied,

  /// Wi-Fi éteint.
  off,
  ready,
}

/// Wi-Fi créé ou rejoint par KATCHI. Seul Android permet d'en créer un ; Mac,
/// Windows et Android permettent d'en rejoindre un.
abstract interface class LocalWifi {
  Future<bool> canHost();
  Future<bool> canJoin();

  /// Crée un Wi-Fi, nommé comme [wanted] si le système l'accepte.
  /// [fast] demande le 5 GHz, que le système peut refuser.
  Future<WifiAccess> host(WifiAccess wanted, {bool fast = true});
  Future<void> stopHosting();
  Future<void> join(WifiAccess access);

  Future<WifiSight> sight();

  /// Fait poser la question par le système, et attend la réponse.
  Future<WifiSight> askSight();

  /// Noms des Wi-Fi proches.
  Future<List<String>> scan();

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
  Future<WifiAccess> host(WifiAccess wanted, {bool fast = true}) async {
    final answer = await _call<Map<Object?, Object?>>('host', {
      'ssid': wanted.ssid,
      'passphrase': wanted.passphrase,
      'fast': fast,
    });
    return WifiAccess(
      ssid: answer!['ssid']! as String,
      passphrase: answer['passphrase']! as String,
      fast: answer['fast'] == true,
    );
  }

  @override
  Future<void> stopHosting() => _call<void>('stopHosting');

  @override
  Future<void> join(WifiAccess access) => _call<void>('join', {
    'ssid': access.ssid,
    'passphrase': access.passphrase,
  });

  @override
  Future<WifiSight> sight() => _sight('sight');

  @override
  Future<WifiSight> askSight() => _sight('askSight');

  static Future<WifiSight> _sight(String method) async {
    try {
      final answer = await _channel.invokeMethod<String>(method);
      return WifiSight.values.asNameMap()[answer] ?? WifiSight.unsupported;
    } on MissingPluginException {
      return WifiSight.unsupported;
    }
  }

  @override
  Future<List<String>> scan() async =>
      (await _call<List<Object?>>('scan'))?.whereType<String>().toList() ??
      const [];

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
