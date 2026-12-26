import 'dart:async';

import 'package:flutter/services.dart';

/// Fichiers confiés à KATCHI par une autre application : menu « Partager »
/// d'Android, « Ouvrir avec » et icône du Dock sur Mac.
abstract interface class IncomingShare {
  /// Fichiers en attente. Ils ne sont donnés qu'une fois.
  Future<List<String>> take();

  /// Prévient qu'il y en a de nouveaux.
  Stream<void> get arrived;
}

class SystemIncomingShare implements IncomingShare {
  SystemIncomingShare() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'arrived') _arrived.add(null);
    });
  }

  static const _channel = MethodChannel('katchi/partage');
  final _arrived = StreamController<void>.broadcast();

  @override
  Stream<void> get arrived => _arrived.stream;

  @override
  Future<List<String>> take() async =>
      await _channel.invokeListMethod<String>('take') ?? const [];
}
