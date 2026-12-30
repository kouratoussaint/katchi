/// Message reçu illisible, trop long ou connexion fermée trop tôt.
class ChannelException implements Exception {
  const ChannelException(this.reason);

  final String reason;

  @override
  String toString() => 'ChannelException($reason)';
}

/// La connexion a cessé de fonctionner. Contrairement aux autres erreurs, un
/// transfert peut reprendre sur une nouvelle connexion.
class ConnectionLost extends ChannelException {
  const ConnectionLost([super.reason = 'connexion perdue']);
}

const oldVersion = 'ancienne version';
