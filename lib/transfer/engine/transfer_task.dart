import 'dart:async';

import '../../core/models/transfer.dart';
import '../../network/transport/message_channel.dart';

/// Mesures réelles d'un transfert en cours.
class TransferUpdate {
  const TransferUpdate({
    required this.status,
    this.transferredBytes = 0,
    this.fileIndex = 0,
    this.fileBytes = 0,
  });

  final TransferStatus status;
  final int transferredBytes;

  /// Position dans la liste du fichier en cours, et octets déjà passés.
  final int fileIndex;
  final int fileBytes;
}

/// Fin d'un transfert autrement que par une réussite.
class TransferStopped implements Exception {
  const TransferStopped(this.outcome, [this.failure]);

  const TransferStopped.failed(TransferFailure this.failure)
    : outcome = TransferOutcome.failed;

  final TransferOutcome outcome;
  final TransferFailure? failure;

  @override
  String toString() => 'TransferStopped(${outcome.name}, ${failure?.name})';
}

/// Silence toléré avant de considérer la connexion perdue.
const transferIdleTimeout = Duration(seconds: 30);
const approvalTimeout = Duration(minutes: 2);

/// Base commune à l'envoi et à la réception.
abstract class TransferTask {
  final _updates = StreamController<TransferUpdate>.broadcast();
  final _waiting = <void Function(TransferStopped)>{};
  TransferStopped? _stopped;

  Stream<TransferUpdate> get updates => _updates.stream;

  void publish(TransferUpdate update) {
    if (!_updates.isClosed) _updates.add(update);
  }

  /// Arrêt demandé par l'utilisateur de cet appareil.
  void cancel() => stop(const TransferStopped(TransferOutcome.cancelled));

  void stop(TransferStopped reason) {
    if (_stopped != null) return;
    _stopped = reason;
    for (final abort in [..._waiting]) {
      abort(reason);
    }
  }

  /// Attend [work], sauf si le transfert s'arrête entre-temps. Ne garde aucune
  /// trace d'un travail achevé : les blocs passés doivent quitter la mémoire.
  Future<T> guard<T>(Future<T> work) {
    final result = Completer<T>();
    void abort(TransferStopped reason) {
      if (!result.isCompleted) result.completeError(reason);
    }

    final stopped = _stopped;
    if (stopped != null) abort(stopped);
    _waiting.add(abort);
    work.then(
      (value) {
        _waiting.remove(abort);
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace trace) {
        _waiting.remove(abort);
        // Un travail abandonné peut échouer plus tard, sans conséquence.
        if (!result.isCompleted) result.completeError(error, trace);
      },
    );
    return result.future;
  }

  /// Exécute [body], prévient l'autre appareil d'un arrêt et ferme tout.
  Future<void> runWith(
    MessageChannel channel,
    Future<void> Function() body,
  ) async {
    try {
      await body();
    } on Object catch (error) {
      final reason = translate(error);
      if (!_closedByPeer) {
        channel.send(switch (reason) {
          TransferStopped(outcome: TransferOutcome.failed, :final failure?) => {
            't': 'error',
            'code': failure.name,
          },
          TransferStopped(outcome: TransferOutcome.refused) => {'t': 'refuse'},
          _ => {'t': 'cancel'},
        });
      }
      throw reason;
    } finally {
      await _updates.close();
      await channel.close();
    }
  }

  bool _closedByPeer = false;

  /// Interprète un message de fin venu de l'autre appareil.
  void checkEnd(Map<String, Object?> message) {
    final stopped = switch (message['t']) {
      'cancel' => const TransferStopped(TransferOutcome.cancelled),
      'refuse' => const TransferStopped(TransferOutcome.refused),
      'error' => TransferStopped.failed(
        TransferFailure.values.asNameMap()[message['code']] ??
            TransferFailure.unknown,
      ),
      _ => null,
    };
    if (stopped != null) {
      _closedByPeer = true;
      throw stopped;
    }
  }

  TransferStopped translate(Object error) => switch (error) {
    TransferStopped() => error,
    ChannelException() || TimeoutException() => const TransferStopped.failed(
      TransferFailure.connectionLost,
    ),
    _ => const TransferStopped.failed(TransferFailure.unknown),
  };
}
