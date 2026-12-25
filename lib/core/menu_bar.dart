import 'dart:async';

import 'package:flutter/services.dart';

/// Raccourcis de la barre du haut du Mac. « Ouvrir » et « Quitter » sont
/// traités par le système lui-même.
enum MenuBarAction { send, receive, stopReceiving, transfers, folder, settings }

abstract interface class MenuBar {
  Future<void> update({
    required bool enabled,
    required bool receiving,

    /// Partage en cours, par exemple « Envoi à Mac, 45 % ».
    String? transfer,
  });

  /// Rouvre la fenêtre si elle est fermée, pour une question à la personne.
  Future<void> showIfHidden();

  Stream<MenuBarAction> get actions;
}

class SystemMenuBar implements MenuBar {
  SystemMenuBar() {
    _channel.setMethodCallHandler((call) async {
      final action = MenuBarAction.values.asNameMap()[call.arguments];
      if (call.method == 'action' && action != null) _actions.add(action);
    });
  }

  static const _channel = MethodChannel('katchi/menubar');
  final _actions = StreamController<MenuBarAction>.broadcast();

  @override
  Stream<MenuBarAction> get actions => _actions.stream;

  @override
  Future<void> update({
    required bool enabled,
    required bool receiving,
    String? transfer,
  }) => _call('update', {
    'enabled': enabled,
    'receiving': receiving,
    'transfer': transfer,
  });

  @override
  Future<void> showIfHidden() => _call('showIfHidden');

  static Future<void> _call(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Fenêtre lancée sans la partie Mac, par exemple dans un essai.
    }
  }
}
