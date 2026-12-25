import 'package:flutter/services.dart';

/// Prévient le système qu'un transfert est en cours : il peut alors continuer
/// écran éteint ou derrière une autre application.
///
/// - Android : service au premier plan, avec sa notification.
/// - iOS : quelques dizaines de secondes, le maximum permis.
/// - macOS : ni ralentissement ni mise en veille.
/// - Windows : rien à faire de plus que d'empêcher la veille.
abstract interface class TransferBackground {
  Future<void> begin(String title);
  Future<void> progress(int percent, String text);
  Future<void> end();
}

class SystemTransferBackground implements TransferBackground {
  const SystemTransferBackground();

  static const _channel = MethodChannel('katchi/background');

  @override
  Future<void> begin(String title) => _call('begin', {'title': title});

  @override
  Future<void> progress(int percent, String text) =>
      _call('progress', {'percent': percent, 'text': text});

  @override
  Future<void> end() => _call('end');

  /// Sans cette aide, le transfert fonctionne tant que KATCHI est à l'écran.
  static Future<void> _call(String method, [Object? arguments]) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on PlatformException {
      // Refusé par le système.
    } on MissingPluginException {
      // Rien à faire sur ce système.
    }
  }
}
