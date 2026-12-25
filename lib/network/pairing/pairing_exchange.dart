import 'dart:async';

import '../transport/message_channel.dart';

/// But d'une connexion. Il est signé : une preuve faite pour l'un ne vaut pas
/// pour l'autre.
enum ConnectionMode { qr, code, transfer }

/// Temps laissé aux deux personnes pour comparer les codes.
const comparisonTimeout = Duration(seconds: 90);

/// Échange les avis des deux utilisateurs. Vrai seulement si les deux ont
/// confirmé ; un refus ou une coupure de l'un met fin à l'attente de l'autre.
Future<bool> agreeOnCode(MessageChannel channel, Future<bool> local) {
  final result = Completer<bool>();
  var localOk = false;
  var peerOk = false;
  void finish(bool value) {
    if (!result.isCompleted) result.complete(value);
  }

  unawaited(
    local.timeout(comparisonTimeout, onTimeout: () => false).then((ok) {
      if (result.isCompleted) return;
      try {
        channel.send({'t': 'decision', 'ok': ok});
      } on Object {
        return finish(false);
      }
      localOk = ok;
      if (!ok || peerOk) finish(ok);
    }),
  );
  unawaited(
    channel
        .receive(timeout: comparisonTimeout + const Duration(seconds: 5))
        .then((message) {
          peerOk = message['t'] == 'decision' && message['ok'] == true;
          if (!peerOk || localOk) finish(peerOk);
        }, onError: (_) => finish(false)),
  );
  return result.future;
}
