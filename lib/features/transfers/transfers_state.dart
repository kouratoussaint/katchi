import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_models.dart';
import '../../network/transport/message_channel.dart';
import '../../security/handshake.dart';
import '../../storage/outgoing_files.dart';
import '../../transfer/engine/receive_task.dart';
import '../../transfer/engine/send_task.dart';
import '../../transfer/engine/speed_meter.dart';
import '../../transfer/engine/transfer_task.dart';
import '../../transfer/protocol/manifest.dart';
import '../devices/devices_state.dart';
import '../devices/local_device.dart';
import '../pairing/pairing_state.dart';

/// Une action nulle n'est pas proposée à l'écran.
class TransferActions {
  const TransferActions({
    required this.cancel,
    this.pause,
    this.resume,
    this.retry,
    this.openReceivedFiles,
  });

  final VoidCallback cancel;

  /// Nuls jusqu'au Lot 05.
  final VoidCallback? pause;
  final VoidCallback? resume;
  final VoidCallback? retry;
  final VoidCallback? openReceivedFiles;
}

class TransfersState {
  const TransfersState({this.active, this.request, this.last});

  final ActiveTransfer? active;

  /// Demande reçue, en attente de la réponse de la personne.
  final IncomingRequest? request;
  final TransferRecord? last;
}

/// Une seule session à la fois : envoi, demande reçue ou réception.
class TransferController extends Notifier<TransfersState> {
  TransferTask? _task;
  bool _busy = false;
  VoidCallback? _retry;
  bool _canReveal = false;

  @override
  TransfersState build() {
    ref.onDispose(() => _task?.cancel());
    return const TransfersState();
  }

  /// Vrai aussi pendant l'attente d'une réponse.
  bool get isBusy => _busy;
  VoidCallback? get retry => _retry;
  bool get canReveal => _canReveal;

  Future<void> send(
    Device peer,
    List<OutgoingItem> items, {
    required VoidCallback retry,
    VoidCallback? onCompleted,
  }) async {
    if (_busy) return;
    _busy = true;
    _retry = null;
    final sources = mergeOutgoing(items);
    final task = _task = SendTask(files: sources);
    await _follow(
      task,
      direction: TransferDirection.send,
      peer: peer,
      items: [for (final outgoing in items) outgoing.item],
      entries: [for (final source in sources) source.entry],
      totalBytes: task.totalBytes,
      body: () async => task.run(await task.guard(_open(peer))),
      onEnd: (end) {
        if (end.outcome == TransferOutcome.completed) {
          onCompleted?.call();
        } else {
          _retry = retry;
        }
        // L'autre appareil a oublié l'association : la refaire au besoin.
        if (end.failure == TransferFailure.notPaired) {
          ref.read(pairedDevicesProvider.notifier).remove(peer);
        }
      },
    );
  }

  Future<MessageChannel> _open(Device peer) async {
    final paired = ref.read(pairedDevicesProvider)[peer.id];
    if (paired == null) {
      throw const TransferStopped.failed(TransferFailure.notPaired);
    }
    final routes = ref
        .read(discoveryControllerProvider.notifier)
        .routes(peer.id);
    final local = await ref.read(localDeviceProvider.future);
    // Une adresse peut être périmée si la réception a redémarré entre-temps.
    for (final route in routes) {
      try {
        return await ref
            .read(pairingClientProvider)
            .openTransfer(
              local,
              address: route.address,
              port: route.port,
              // L'empreinte vérifiée lors de l'association fait foi.
              expected: paired.fingerprint,
            );
      } on PairingException {
        continue;
      }
    }
    throw const TransferStopped.failed(TransferFailure.unreachable);
  }

  /// Appelé par le serveur pour chaque session entrante authentifiée.
  Future<void> receive(MessageChannel channel, PairedDevice peer) async {
    final paired = ref.read(pairedDevicesProvider)[peer.device.id];
    final refusal =
        paired == null ||
            !constantTimeEquals(paired.fingerprint, peer.fingerprint)
        ? TransferFailure.notPaired
        : _busy
        ? TransferFailure.busy
        : null;
    if (refusal != null) {
      channel.send({'t': 'error', 'code': refusal.name});
      return;
    }
    _busy = true;
    final sender = peer.device;
    ReceiveTask? task;
    try {
      final storage = await ref.read(receivedFilesProvider.future);
      final current = _task = task = ReceiveTask(storage: storage);
      final accepted = Completer<void>();
      final done = current.run(
        channel,
        onRequest: () {
          if (!ref.mounted) return;
          state = TransfersState(
            last: state.last,
            request: IncomingRequest(
              id: '${identityHashCode(current)}',
              sender: sender,
              items: summarizeManifest(current.entries),
            ),
          );
        },
        onAccepted: accepted.complete,
      );
      await Future.any([accepted.future, done.then((_) {}, onError: (_) {})]);
      if (!accepted.isCompleted || !ref.mounted) return;
      _retry = null;
      _canReveal = storage.canReveal;
      await _follow(
        current,
        direction: TransferDirection.receive,
        peer: sender,
        items: state.request!.items,
        entries: current.entries,
        totalBytes: current.totalBytes,
        savedIn: storage.label,
        body: () => done,
      );
    } finally {
      if (identical(_task, task)) _release();
    }
  }

  void accept() => switch (_task) {
    final ReceiveTask task => task.accept(),
    _ => null,
  };

  void refuse() => switch (_task) {
    final ReceiveTask task => task.refuse(),
    _ => null,
  };

  void cancel() => _task?.cancel();

  Future<void> openReceivedFiles() async {
    try {
      await (await ref.read(receivedFilesProvider.future)).reveal();
    } on Object {
      // L'emplacement est déjà écrit en clair à l'écran.
    }
  }

  void _release() {
    _task = null;
    _busy = false;
    if (ref.mounted) state = TransfersState(last: state.last);
  }

  /// Affiche le transfert à partir de ses seules mesures, puis son résultat.
  Future<void> _follow(
    TransferTask task, {
    required TransferDirection direction,
    required Device peer,
    required List<FileItem> items,
    required List<ManifestEntry> entries,
    required int totalBytes,
    required Future<void> Function() body,
    void Function(TransferStopped end)? onEnd,
    String? savedIn,
  }) async {
    final clock = Stopwatch();
    final speed = SpeedMeter();
    void show(TransferUpdate update) {
      if (!ref.mounted) return;
      final running = update.status == TransferStatus.running;
      if (running) {
        clock.start();
        speed.add(clock.elapsed, update.transferredBytes);
      }
      final entry = entries[update.fileIndex];
      state = TransfersState(
        last: state.last,
        active: ActiveTransfer(
          direction: direction,
          peer: peer,
          status: update.status,
          items: items,
          transferredBytes: update.transferredBytes,
          totalBytes: totalBytes,
          bytesPerSecond: running ? speed.bytesPerSecond : null,
          remaining: running
              ? speed.remaining(totalBytes - update.transferredBytes)
              : null,
          currentItem: running && !entry.isFolder
              ? FileItem.file(
                  id: entry.path,
                  name: entry.path.split('/').last,
                  bytes: entry.size,
                )
              : null,
          currentItemBytes: update.fileBytes,
        ),
      );
    }

    show(
      TransferUpdate(
        status: direction == TransferDirection.send
            ? TransferStatus.waitingForApproval
            : TransferStatus.running,
      ),
    );
    final updates = task.updates.listen(show);
    final awake = ref.read(keepAwakeProvider);
    unawaited(awake(true));
    var stopped = const TransferStopped(TransferOutcome.completed);
    try {
      await body();
    } on Object catch (error) {
      stopped = task.translate(error);
    }
    unawaited(awake(false));
    unawaited(updates.cancel());
    _task = null;
    _busy = false;
    if (!ref.mounted) return;
    onEnd?.call(stopped);
    final completed = stopped.outcome == TransferOutcome.completed;
    state = TransfersState(
      last: TransferRecord(
        direction: direction,
        peerName: peer.name,
        outcome: stopped.outcome,
        failure: stopped.failure,
        fileCount: entries.where((entry) => !entry.isFolder).length,
        bytes: totalBytes,
        finishedAt: ref.read(clockProvider)(),
        duration: clock.elapsed,
        savedIn: completed ? savedIn : null,
      ),
    );
  }
}

final transferControllerProvider =
    NotifierProvider<TransferController, TransfersState>(
      TransferController.new,
    );

final activeTransferProvider = Provider<ActiveTransfer?>(
  (ref) => ref.watch(transferControllerProvider.select((s) => s.active)),
);

/// Dernier transfert achevé depuis l'ouverture de l'application.
final lastResultProvider = Provider<TransferRecord?>(
  (ref) => ref.watch(transferControllerProvider.select((s) => s.last)),
);

final incomingRequestsProvider = Provider<List<IncomingRequest>>(
  (ref) => [?ref.watch(transferControllerProvider.select((s) => s.request))],
);

/// Vrai si un nouvel envoi doit attendre.
final transferBusyProvider = Provider<bool>(
  (ref) => ref.watch(
    transferControllerProvider.select(
      (s) => s.active != null || s.request != null,
    ),
  ),
);

/// Historique local, du plus récent au plus ancien. Livré au Lot 05.
final historyProvider = Provider<List<TransferRecord>>((ref) => const []);

final transferActionsProvider = Provider<TransferActions?>((ref) {
  // Les actions possibles changent avec le dernier résultat.
  ref.watch(lastResultProvider);
  final controller = ref.watch(transferControllerProvider.notifier);
  return TransferActions(
    cancel: controller.cancel,
    retry: controller.retry,
    openReceivedFiles: controller.canReveal
        ? controller.openReceivedFiles
        : null,
  );
});
