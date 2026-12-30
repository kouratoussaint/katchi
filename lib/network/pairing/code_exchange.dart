import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/models/device.dart';
import '../../security/handshake.dart';
import '../transport/message_channel.dart';
import 'pairing_models.dart';

/// But d'une connexion. Il est signé : une preuve faite pour l'un ne vaut pas
/// pour l'autre. « saisie » remplace « code », la comparaison des versions
/// 0.7 et antérieures.
enum ConnectionMode { qr, saisie, transfer, groupe }

/// Temps laissé pour dicter et taper le code.
const codeTimeout = Duration(minutes: 2);
const maxCodeAttempts = 3;

/// Un code à six chiffres tient sur vingt bits.
const _rounds = 20;

/// Côté qui demande la connexion : montre un code tiré au hasard et vérifie
/// que l'autre appareil le connaît aussi. Réussit, ou lève une exception.
Future<void> showCode(
  MessageChannel channel,
  HandshakeTranscript transcript,
  Device peer,
  void Function(PendingCode) onCode,
) async {
  for (var attempt = 0; attempt < maxCodeAttempts; attempt++) {
    final code = randomCode();
    final pending = PendingCode(peer: peer, code: code, retry: attempt > 0);
    onCode(pending);
    final message = await Future.any([
      channel.receive(timeout: codeTimeout + const Duration(seconds: 10)),
      // Ne se termine que si la personne renonce.
      pending.answer.then((_) => const <String, Object?>{'t': 'cancel'}),
    ]);
    if (message['t'] == 'cancel') {
      channel.send({'t': 'cancel'});
      throw const PairingException(PairingFailure.refused);
    }
    _check(message, 'typed');
    if (await _proveCode(channel, transcript, int.parse(code))) return;
  }
  throw const PairingException(PairingFailure.wrongCode);
}

/// Côté qui reçoit la demande : la personne tape le code affiché sur l'autre
/// écran. [onCode] est appelé de nouveau après une erreur.
Future<void> enterCode(
  MessageChannel channel,
  HandshakeTranscript transcript,
  Device peer,
  void Function(PendingCode) onCode,
) async {
  channel.send({'t': 'enter'});
  for (var attempt = 0; attempt < maxCodeAttempts; attempt++) {
    final pending = PendingCode(peer: peer, retry: attempt > 0);
    onCode(pending);
    // L'autre appareil peut renoncer pendant la saisie.
    final next = channel.receive(
      timeout: codeTimeout + const Duration(seconds: 10),
    );
    unawaited(next.then((_) {}, onError: (_) {}));
    final typed = await Future.any<Object?>([
      pending.answer.timeout(codeTimeout, onTimeout: () => null),
      next.then((_) => null, onError: (_) => null),
    ]);
    if (typed is! String || !RegExp(r'^\d{6}$').hasMatch(typed)) {
      throw const PairingException(PairingFailure.refused);
    }
    channel.send({'t': 'typed'});
    if (await _checkCode(channel, transcript, int.parse(typed), next)) return;
    if (attempt < maxCodeAttempts - 1) channel.send({'t': 'retry'});
  }
  throw const PairingException(PairingFailure.wrongCode);
}

/// Les deux appareils prouvent, un bit après l'autre, qu'ils ont le même code,
/// sans jamais l'envoyer. Chacun s'engage sur un bit avant de voir celui de
/// l'autre : un intermédiaire doit deviner chaque bit, et une seule erreur
/// arrête tout. C'est le principe de la « Passkey Entry » du Bluetooth.
Future<bool> _proveCode(
  MessageChannel channel,
  HandshakeTranscript transcript,
  int code,
) async {
  for (var round = 0; round < _rounds; round++) {
    final nonce = secureRandomBytes(16);
    channel.send({
      't': 'commit',
      'c': base64.encode(_commit(transcript, 'demande', round, code, nonce)),
    });
    final answer = await channel.receive();
    // Le code tapé était faux : en montrer un autre.
    if (answer['t'] == 'retry') return false;
    _check(answer, 'commit');
    channel.send({'t': 'open', 'n': base64.encode(nonce)});
    final opened = await channel.receive();
    if (opened['t'] == 'retry') return false;
    _check(opened, 'open');
    final expected = _commit(
      transcript,
      'reception',
      round,
      code,
      _decode(opened['n']),
    );
    if (!constantTimeEquals(expected, _decode(answer['c']))) {
      throw const PairingException(PairingFailure.wrongIdentity);
    }
  }
  return true;
}

Future<bool> _checkCode(
  MessageChannel channel,
  HandshakeTranscript transcript,
  int code,
  Future<Map<String, Object?>> first,
) async {
  for (var round = 0; round < _rounds; round++) {
    final commit = await (round == 0 ? first : channel.receive());
    _check(commit, 'commit');
    final nonce = secureRandomBytes(16);
    channel.send({
      't': 'commit',
      'c': base64.encode(_commit(transcript, 'reception', round, code, nonce)),
    });
    final opened = await channel.receive();
    _check(opened, 'open');
    final expected = _commit(
      transcript,
      'demande',
      round,
      code,
      _decode(opened['n']),
    );
    // Ne pas ouvrir son propre engagement : il révélerait le bit suivant.
    if (!constantTimeEquals(expected, _decode(commit['c']))) return false;
    channel.send({'t': 'open', 'n': base64.encode(nonce)});
  }
  return true;
}

List<int> _commit(
  HandshakeTranscript transcript,
  String role,
  int round,
  int code,
  List<int> nonce,
) => Hmac(
  sha256,
  nonce,
).convert(transcript.codeRound(role, round, code >> round & 1)).bytes;

void _check(Map<String, Object?> message, String type) {
  if (message['t'] == type) return;
  throw PairingException(
    message['t'] == 'error'
        ? PairingFailure.values.asNameMap()[message['code']] ??
              PairingFailure.interrupted
        : PairingFailure.incompatible,
  );
}

List<int> _decode(Object? value) {
  final bytes = base64.decode(value! as String);
  if (bytes.length > 64) throw const ChannelException('trop long');
  return bytes;
}
