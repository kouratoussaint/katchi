import 'dart:async';

import 'background.dart';

/// Garde l'appareil éveillé tant qu'un partage avance. Un partage de groupe et
/// une réception peuvent se croiser : l'arrêt attend la fin des deux.
class Activity {
  Activity(this._background, this._awake);

  final TransferBackground _background;
  final Future<void> Function(bool) _awake;
  final _running = <(Object, String)>[];

  bool get isRunning => _running.isNotEmpty;

  void begin(Object key, String title) {
    if (_running.any((task) => identical(task.$1, key))) return;
    if (!isRunning) unawaited(_awake(true));
    _running.add((key, title));
    unawaited(_background.begin(title));
  }

  /// Seul le dernier commencé s'affiche.
  void progress(Object key, int percent, String text) {
    if (!isRunning || !identical(_running.last.$1, key)) return;
    unawaited(_background.progress(percent, text));
  }

  void end(Object key) {
    final before = _running.length;
    _running.removeWhere((task) => identical(task.$1, key));
    if (_running.length == before) return;
    if (isRunning) {
      unawaited(_background.begin(_running.last.$2));
    } else {
      unawaited(_awake(false));
      unawaited(_background.end());
    }
  }
}
