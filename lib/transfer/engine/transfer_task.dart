import 'dart:async';

import 'package:meta/meta.dart';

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

/// Silence toléré avant de considérer la connexion perdue, et signe de vie
/// donné entre-temps.
const transferIdleTimeout = Duration(seconds: 20);
const keepAliveEvery = Duration(seconds: 5);
const approvalTimeout = Duration(minutes: 2);

/// Dans un groupe, tout le monde n'a pas les yeux sur son écran.
const groupApprovalTimeout = Duration(minutes: 10);

/// Durée de vie d'une session en pause ou interrompue.
const sessionTimeout = Duration(minutes: 10);

/// Base commune à l'envoi et à la réception.
///
/// La connexion peut changer en cours de route : [attach] en installe une,
/// [breakConnection] l'abandonne sans arrêter le transfert.
abstract class TransferTask {
  final _updates = StreamController<TransferUpdate>.broadcast();
  final _waiting = <void Function(Object), bool>{};
  TransferStopped? _stopped;
  MessageChannel? _channel;
  bool _endedByPeer = false;
  Completer<void>? _pause;
  Timer? _pauseLimit;

  Stream<TransferUpdate> get updates => _updates.stream;

  @protected
  MessageChannel? get connection => _channel;

  @protected
  bool get isStopped => _stopped != null || _endedByPeer;

  bool get isPaused => _pause != null;

  @protected
  void publish(TransferUpdate update) {
    if (!_updates.isClosed) _updates.add(update);
  }

  void pause();
  void resume();

  /// Entrées rangées chez le destinataire, à compter de la première.
  int get kept;

  /// Entrées déjà rangées avant ce transfert, lors d'un envoi arrêté.
  int get alreadyKept;

  /// Désigne ce transfert, une fois accepté. Un nouvel essai le rappelle.
  String? get token;

  /// Dit à l'autre appareil, avec la fin, ce qui a été rangé.
  @protected
  Map<String, Object?> get endDetails => const {};

  @protected
  void readEnd(Map<String, Object?> message) {}

  /// Arrêt demandé par l'utilisateur de cet appareil.
  void cancel() => stop(const TransferStopped(TransferOutcome.cancelled));

  void stop(TransferStopped reason) {
    if (_stopped != null) return;
    _stopped = reason;
    _pauseLimit?.cancel();
    for (final abort in [..._waiting.keys]) {
      abort(reason);
    }
  }

  @protected
  void attach(MessageChannel channel) => _channel = channel;

  @protected
  void breakConnection() {
    final channel = _channel;
    if (channel == null) return;
    _channel = null;
    unawaited(channel.close());
    for (final MapEntry(key: abort, value: online) in [..._waiting.entries]) {
      if (online) abort(const ConnectionLost());
    }
  }

  /// Une pause trop longue met fin à la session.
  @protected
  void setPaused({required bool paused}) {
    if (paused == isPaused || _stopped != null) return;
    if (paused) {
      _pause = Completer<void>();
      _pauseLimit = Timer(
        sessionTimeout,
        () => stop(const TransferStopped.failed(TransferFailure.expired)),
      );
    } else {
      _pauseLimit?.cancel();
      _pause!.complete();
      _pause = null;
    }
  }

  @protected
  Future<void> whilePaused() async {
    while (_pause != null) {
      await online(_pause!.future);
    }
  }

  /// Attend [work], sauf si le transfert s'arrête entre-temps. Ne garde aucune
  /// trace d'un travail achevé : les blocs passés doivent quitter la mémoire.
  Future<T> guard<T>(Future<T> work) => _guard(work, online: false);

  /// Comme [guard], et s'interrompt aussi si la connexion est perdue.
  @protected
  Future<T> online<T>(Future<T> work) => _guard(work, online: true);

  Future<T> _guard<T>(Future<T> work, {required bool online}) {
    final result = Completer<T>();
    void abort(Object reason) {
      if (!result.isCompleted) result.completeError(reason);
    }

    final stopped = _stopped;
    if (stopped != null) {
      abort(stopped);
    } else if (online && _channel == null) {
      abort(const ConnectionLost());
    }
    _waiting[abort] = online;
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
  @protected
  Future<void> runWith(
    MessageChannel channel,
    Future<void> Function() body,
  ) async {
    attach(channel);
    try {
      await body();
    } on Object catch (error) {
      final reason = translate(error);
      if (!_endedByPeer) {
        _channel?.send(switch (reason) {
          TransferStopped(outcome: TransferOutcome.failed, :final failure?) => {
            't': 'error',
            'code': failure.name,
            ...endDetails,
          },
          TransferStopped(outcome: TransferOutcome.refused) => {'t': 'refuse'},
          _ => {'t': 'cancel', ...endDetails},
        });
      }
      throw reason;
    } finally {
      // Libère les lectures encore en attente.
      stop(const TransferStopped(TransferOutcome.completed));
      await _updates.close();
      await _channel?.close();
    }
  }

  /// Interprète un message de fin venu de l'autre appareil.
  @protected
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
      readEnd(message);
      _endedByPeer = true;
      throw stopped;
    }
  }

  TransferStopped translate(Object error) => switch (error) {
    TransferStopped() => error,
    ConnectionLost() => const TransferStopped.failed(
      TransferFailure.connectionLost,
    ),
    _ => const TransferStopped.failed(TransferFailure.unknown),
  };
}
