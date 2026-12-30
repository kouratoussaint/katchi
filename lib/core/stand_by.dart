import 'dart:async';

import 'package:flutter/services.dart';

/// Garde KATCHI à l'écoute quand son écran n'est plus affiché. Seul Android le
/// permet, avec une notification visible et un bouton pour arrêter.
abstract interface class StandBy {
  /// Faux si le système refuse : KATCHI doit alors se taire.
  Future<bool> begin(String title, String text);
  Future<void> end();

  /// La personne a touché « Arrêter » dans la notification.
  Stream<void> get stopped;

  /// Quitte l'écran sans fermer KATCHI.
  Future<bool> leave();
}

class AndroidStandBy implements StandBy {
  AndroidStandBy() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stopped') _stopped.add(null);
    });
  }

  static const _channel = MethodChannel('katchi/standby');
  final _stopped = StreamController<void>.broadcast();

  @override
  Stream<void> get stopped => _stopped.stream;

  @override
  Future<bool> begin(String title, String text) =>
      _call('begin', {'title': title, 'text': text});

  @override
  Future<void> end() => _call('end');

  @override
  Future<bool> leave() => _call('leave');

  static Future<bool> _call(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
