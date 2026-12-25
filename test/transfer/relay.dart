import 'dart:async';
import 'dart:io';

/// Câble entre deux appareils, que l'on peut couper puis rebrancher.
class Relay {
  Relay._(this._server, this._target) {
    _server.listen(_forward);
  }

  static Future<Relay> start(int target) async =>
      Relay._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), target);

  final ServerSocket _server;
  final int _target;
  final _sockets = <Socket>{};

  int cuts = 0;
  int forwarded = 0;

  /// Vrai tant que toute nouvelle connexion doit échouer.
  bool blocked = false;

  int get port => _server.port;

  Future<void> _forward(Socket near) async {
    if (blocked) return near.destroy();
    final Socket far;
    try {
      far = await Socket.connect(InternetAddress.loopbackIPv4, _target);
    } on SocketException {
      return near.destroy();
    }
    _sockets.addAll([near, far]);
    void link(Socket from, Socket to, {bool count = false}) {
      unawaited(
        to
            .addStream(
              from.map((bytes) {
                if (count) forwarded += bytes.length;
                return bytes;
              }),
            )
            .then((_) => to.close(), onError: (_) => to.destroy())
            .then((_) {}, onError: (_) {}),
      );
      unawaited(to.done.then((_) {}, onError: (_) {}));
    }

    link(near, far, count: true);
    link(far, near);
  }

  void cut() {
    cuts++;
    for (final socket in _sockets) {
      socket.destroy();
    }
    _sockets.clear();
  }

  Future<void> close() async {
    cut();
    await _server.close();
  }
}
