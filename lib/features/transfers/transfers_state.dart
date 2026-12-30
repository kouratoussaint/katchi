import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/models/transfer.dart';
import '../../core/notifications.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_client.dart';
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
import '../devices/trusted_state.dart';
import '../groups/groups_state.dart';
import '../history/history_state.dart';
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

  /// Appareil de la session en cours.
  Device? _peer;
  String? _lastSender;

  /// Ce qu'un envoi arrêté a déjà rangé ici, par expéditeur.
  final _parts = <String, KeptPart>{};

  /// Envoi arrêté que le prochain vers cet appareil doit terminer.
  (String peer, String token)? _again;

  /// Heures d'arrivée du dernier partage arrêté, par désignation.
  final _pastArrivals = <String, List<DateTime>>{};

  /// Dernière réception, même achevée : l'expéditeur peut n'avoir pas reçu la
  /// confirmation et la redemander.
  ReceiveTask? _lastReceived;

  /// Se termine quand la session en cours libère la place.
  Completer<void> _free = Completer<void>()..complete();

  @override
  TransfersState build() {
    ref.onDispose(() => _task?.cancel());
    // « Accepter », touché dans la notification.
    final accepted = ref.watch(notificationsProvider).accepted.listen((id) {
      if (state.request?.id == id) accept();
    });
    ref.onDispose(accepted.cancel);
    return const TransfersState();
  }

  /// Vrai aussi pendant l'attente d'une réponse.
  bool get isBusy => _busy;
  bool get isInterrupted => state.active?.status == TransferStatus.interrupted;
  VoidCallback? get retry => _retry;
  bool get canReveal => _canReveal;

  Future<void> send(
    Device peer,
    List<OutgoingItem> items, {
    required VoidCallback retry,
    VoidCallback? onCompleted,
  }) async {
    if (_busy) return;
    _begin(peer);
    _retry = null;
    unawaited(ref.read(notificationsProvider).prepare());
    final sources = mergeOutgoing(items);
    final again = _again;
    _again = null;
    final task = _task = SendTask(
      files: sources,
      again: again?.$1 == peer.id ? again!.$2 : null,
      newHash: ref.read(fileHashProvider),
    );
    await _follow(
      task,
      direction: TransferDirection.send,
      peer: peer,
      items: [for (final outgoing in items) outgoing.item],
      entries: [for (final source in sources) source.entry],
      totalBytes: task.totalBytes,
      again: task.again,
      body: () async {
        ReachableDevice? last;
        Future<MessageChannel> connect() =>
            _open(peer, last: last, onRoute: (route) => last = route);
        await task.run(await task.guard(connect()), reconnect: connect);
      },
      onEnd: (end) {
        if (end.outcome == TransferOutcome.completed) {
          onCompleted?.call();
        } else {
          final token = task.token ?? task.again;
          _retry = () {
            if (token != null) _again = (peer.id, token);
            retry();
          };
        }
        // L'autre appareil a oublié l'association : la refaire au besoin.
        if (end.failure == TransferFailure.notPaired) {
          ref.read(pairedDevicesProvider.notifier).remove(peer);
          ref.read(doubtedProvider.notifier).add(peer.id);
        }
      },
    );
  }

  void _begin(Device peer) {
    _busy = true;
    _peer = peer;
    _free = Completer<void>();
  }

  void _release() {
    _task = null;
    _peer = null;
    _busy = false;
    if (!_free.isCompleted) _free.complete();
  }

  Future<MessageChannel> _open(
    Device peer, {
    required ValueChanged<ReachableDevice> onRoute,
    ReachableDevice? last,
  }) async {
    final known = ref.read(knownPeersProvider)[peer.id];
    if (known == null) {
      throw const TransferStopped.failed(TransferFailure.notPaired);
    }
    return openPeer(
      ref,
      peer,
      fingerprint: known.fingerprint,
      onRoute: onRoute,
      last: last,
    );
  }

  /// Appelé par le serveur pour chaque session entrante authentifiée.
  Future<void> receive(MessageChannel channel, PairedDevice peer) async {
    void refuse(TransferFailure reason) =>
        channel.send({'t': 'error', 'code': reason.name});

    final paired = ref.read(pairedDevicesProvider)[peer.device.id];
    final groups = ref.read(groupsControllerProvider.notifier);
    final linked =
        paired != null &&
        constantTimeEquals(paired.fingerprint, peer.fingerprint);
    if (!linked && !groups.knows(peer)) {
      return refuse(TransferFailure.notPaired);
    }
    final sender = peer.device;
    final trusted = ref.read(trustedPeersProvider.notifier);
    if (linked &&
        trusted.contains(sender.id) &&
        paired.device.name != sender.name) {
      unawaited(trusted.trust(peer));
      ref.read(pairedDevicesProvider.notifier).add(peer);
    }
    final offer = await greetSender(channel);
    if (!ref.mounted) return;
    final last = _lastReceived;
    if (offer['t'] == 'resume') {
      // Le jeton ne vaut que pour l'appareil à qui il a été donné.
      if (last == null ||
          _lastSender != sender.id ||
          !last.opens(offer['token'])) {
        return refuse(TransferFailure.expired);
      }
      last.resumeOn(channel);
      return channel.closed;
    }
    // Un nouvel envoi du même appareil remplace celui qu'il a abandonné.
    if (_busy && _peer?.id == sender.id && isInterrupted) {
      _task?.cancel();
      await _free.future;
    }
    if (_busy || !ref.mounted) return refuse(TransferFailure.busy);

    _begin(sender);
    ReceiveTask? task;
    try {
      final storage = await ref.read(receivedFilesProvider.future);
      final current = _task = task = _lastReceived = ReceiveTask(
        storage: storage,
        previous: _parts[sender.id],
        newHash: ref.read(fileHashProvider),
      );
      _lastSender = sender.id;
      final accepted = Completer<void>();
      final freely = trusted.sendsFreely(peer);
      var items = const <FileItem>[];
      final group = switch (groups.find(offer['group'])) {
        final group? when group.contains(sender.id) => group.name,
        _ => null,
      };
      final done = current.run(
        channel,
        offer,
        onRequest: () {
          if (!ref.mounted) return;
          items = summarizeManifest(current.entries);
          // Accord donné d'avance à cet appareil, dans Réglages.
          if (freely) return current.accept();
          state = TransfersState(
            last: state.last,
            request: IncomingRequest(
              id: '${identityHashCode(current)}',
              sender: sender,
              items: items,
              alreadyHere: _sizeOf(current.entries.take(current.alreadyKept)),
              group: group,
            ),
          );
          _notify(
            KatchiNotification.request,
            group == null
                ? '${sender.name} vous envoie des fichiers'
                : '${sender.name} partage avec $group',
            '${formatBytes(current.totalBytes - _sizeOf(current.entries.take(current.alreadyKept)))}. Touchez pour répondre dans '
            'les ${group == null ? 2 : 10} minutes.',
            request: '${identityHashCode(current)}',
          );
        },
        onAccepted: accepted.complete,
      );
      await Future.any([accepted.future, done.then((_) {}, onError: (_) {})]);
      if (ref.mounted) {
        unawaited(
          ref.read(notificationsProvider).dismiss(KatchiNotification.request),
        );
      }
      if (!accepted.isCompleted || !ref.mounted) return;
      _retry = null;
      _canReveal = storage.canReveal;
      await _follow(
        current,
        direction: TransferDirection.receive,
        peer: sender,
        items: items,
        entries: current.entries,
        totalBytes: current.totalBytes,
        savedIn: storage.label,
        again: current.previous?.token,
        places: () => current.places,
        body: () => done,
      );
    } finally {
      final part = task?.part;
      if (part == null || part.entries.isEmpty || _finished(task!)) {
        _parts.remove(sender.id);
      } else {
        _parts[sender.id] = part;
      }
      if (identical(_task, task)) {
        _release();
        if (ref.mounted) state = TransfersState(last: state.last);
      }
    }
  }

  static int _sizeOf(Iterable<ManifestEntry> entries) =>
      entries.fold(0, (sum, e) => sum + (e.isFolder ? 0 : e.size));

  static bool _finished(ReceiveTask task) =>
      task.token != null && task.kept == task.entries.length;

  Future<void> cancelAndWait() async {
    _task?.cancel();
    await _free.future.timeout(const Duration(seconds: 5), onTimeout: () {});
  }

  /// Refuse la demande ou arrête la réception en cours, et laisse le temps de
  /// prévenir l'expéditeur.
  Future<void> endReception() async {
    final task = _task;
    if (task is! ReceiveTask) return;
    if (state.request != null) {
      task.refuse();
    } else {
      task.cancel();
    }
    await _free.future.timeout(const Duration(seconds: 5), onTimeout: () {});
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
  void pause() => _task?.pause();
  void resume() => _task?.resume();

  Future<void> openReceivedFiles() async {
    try {
      await (await ref.read(receivedFilesProvider.future)).reveal();
    } on Object {
      // L'emplacement est déjà écrit en clair à l'écran.
    }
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
    String? again,
    Map<String, String> Function()? places,
  }) async {
    final clock = Stopwatch();
    var speed = SpeedMeter();
    final activity = ref.read(activityProvider);
    final title = direction == TransferDirection.send
        ? 'Envoi vers ${peer.name}'
        : 'Réception depuis ${peer.name}';
    final startedAt = ref.read(clockProvider)();
    // Heure à laquelle chaque élément est arrivé : ils partent l'un après
    // l'autre, dans cet ordre.
    final arrivals = <DateTime>[];
    final past = _pastArrivals[again] ?? const <DateTime>[];
    var arrived = 0;
    void follow(int transferred) {
      while (arrivals.length < items.length) {
        final next = arrived + items[arrivals.length].bytes;
        if (next > transferred) return;
        arrived = next;
        final i = arrivals.length;
        final before = i < past.length && i < _wholeItems(entries, task);
        arrivals.add(before ? past[i] : ref.read(clockProvider)());
      }
    }

    int? shown;
    void show(TransferUpdate update) {
      if (!ref.mounted) return;
      final percent = totalBytes == 0
          ? 0
          : update.transferredBytes * 100 ~/ totalBytes;
      // Une fois par centième et par changement d'état, pas à chaque mesure.
      final step = update.status.index * 1000 + percent;
      if (step != shown) {
        shown = step;
        activity.progress(task, percent, switch (update.status) {
          TransferStatus.waitingForApproval => 'J’attends sa réponse',
          TransferStatus.running => '$percent %',
          TransferStatus.paused => 'En pause, $percent %',
          TransferStatus.interrupted => 'Ça va reprendre, $percent %',
          TransferStatus.verifying => 'Je vérifie que tout est là',
        });
      }
      final running = update.status == TransferStatus.running;
      if (update.transferredBytes > 0) follow(update.transferredBytes);
      if (running) {
        clock.start();
        speed.add(clock.elapsed, update.transferredBytes);
      } else {
        // Une pause ou une coupure ne doit pas fausser la vitesse.
        speed = SpeedMeter();
      }
      if (update.status == TransferStatus.interrupted && !isInterrupted) {
        _notify(
          KatchiNotification.result,
          'Je ne vois plus ${peer.name}',
          'Le partage reprendra tout seul s’il revient dans les 10 minutes.',
        );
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

    activity.begin(task, title);
    show(
      TransferUpdate(
        status: direction == TransferDirection.send
            ? TransferStatus.waitingForApproval
            : TransferStatus.running,
      ),
    );
    final updates = task.updates.listen(show);
    var stopped = const TransferStopped(TransferOutcome.completed);
    try {
      await body();
    } on Object catch (error) {
      stopped = task.translate(error);
    }
    activity.end(task);
    unawaited(updates.cancel());
    _release();
    if (!ref.mounted) return;
    onEnd?.call(stopped);
    final completed = stopped.outcome == TransferOutcome.completed;
    if (completed) follow(totalBytes);
    final now = ref.read(clockProvider)();
    final kept = keptByItem(entries, completed ? entries.length : task.kept);
    final keptFiles = kept.fold(0, (sum, item) => sum + item.files);
    final token = task.token;
    if (token != null) {
      _pastArrivals.clear();
      if (!completed) _pastArrivals[token] = arrivals;
    }
    final found = places?.call() ?? const <String, String>{};
    final record = TransferRecord(
      startedAt: startedAt,
      items: [
        for (final (i, item) in items.indexed)
          SharedItem(
            name: item.name,
            kind: item.kind,
            bytes: item.bytes,
            childCount: item.childCount,
            doneAt: !kept[i].complete
                ? null
                : i < arrivals.length
                ? arrivals[i]
                : now,
            keptFiles: kept[i].complete || kept[i].files == 0
                ? null
                : kept[i].files,
            place: found[item.id],
          ),
      ],
      direction: direction,
      peerName: peer.name,
      outcome: stopped.outcome,
      failure: stopped.failure,
      fileCount: entries.where((entry) => !entry.isFolder).length,
      bytes: totalBytes,
      finishedAt: now,
      keptFiles: keptFiles,
      duration: clock.elapsed,
      savedIn: keptFiles > 0 ? savedIn : null,
      apps: items.where((item) => item.kind == FileKind.app).length,
    );
    state = TransfersState(last: record);
    unawaited(ref.read(historyControllerProvider.notifier).add(record));
    _notify(
      KatchiNotification.result,
      switch (stopped.outcome) {
        TransferOutcome.completed =>
          direction == TransferDirection.send
              ? 'Tout est envoyé'
              : 'Tout est arrivé',
        TransferOutcome.cancelled => 'Partage arrêté',
        TransferOutcome.refused => 'Envoi refusé',
        TransferOutcome.failed => 'Le partage n’a pas abouti',
      },
      record.isPartial
          ? '${peer.name}, ${keptCount(record)} bien arrivés'
          : '${peer.name}, ${formatFileCount(record.fileCount)}, '
                '${formatBytes(totalBytes)}',
    );
  }

  /// Éléments complets avant même ce transfert, lors d'un nouvel essai.
  static int _wholeItems(List<ManifestEntry> entries, TransferTask task) =>
      task.alreadyKept == 0
      ? 0
      : keptByItem(
          entries,
          task.alreadyKept,
        ).takeWhile((item) => item.complete).length;

  void _notify(
    KatchiNotification kind,
    String title,
    String body, {
    String? request,
  }) {
    if (ref.read(appVisibleProvider)()) return;
    unawaited(
      ref.read(notificationsProvider).show(kind, title, body, request: request),
    );
  }
}

/// Ouvre une session avec un appareil dont l'empreinte est connue.
///
/// [last] est la dernière adresse qui a fonctionné. Après une coupure, la
/// recherche peut ne pas avoir encore retrouvé l'appareil.
Future<MessageChannel> openPeer(
  Ref ref,
  Device peer, {
  required List<int> fingerprint,
  required ValueChanged<ReachableDevice> onRoute,
  ReachableDevice? last,
}) async {
  final discovery = ref.read(discoveryControllerProvider.notifier);
  if (last != null && !discovery.isRunning) unawaited(discovery.start());
  final local = await ref.read(localDeviceProvider.future);
  // Une adresse peut être périmée si la réception a redémarré entre-temps.
  final client = ref.read(pairingClientProvider);
  for (final route in [...discovery.routes(peer.id), ?last]) {
    try {
      final channel = await client.openTransfer(
        local,
        address: route.address,
        port: route.port,
        // L'empreinte vérifiée lors de l'association fait foi.
        expected: fingerprint,
      );
      onRoute(route);
      return channel;
    } on PairingException {
      continue;
    }
  }
  throw const TransferStopped.failed(TransferFailure.unreachable);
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

/// Résultat déjà vu : « Transferts » montre alors la liste des partages.
class SeenResult extends Notifier<TransferRecord?> {
  @override
  TransferRecord? build() => null;

  void dismiss() => state = ref.read(lastResultProvider);
}

final seenResultProvider = NotifierProvider<SeenResult, TransferRecord?>(
  SeenResult.new,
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

final transferActionsProvider = Provider<TransferActions?>((ref) {
  // Les actions possibles changent avec le dernier résultat.
  ref.watch(lastResultProvider);
  final controller = ref.watch(transferControllerProvider.notifier);
  return TransferActions(
    cancel: controller.cancel,
    pause: controller.pause,
    resume: controller.resume,
    retry: controller.retry,
    openReceivedFiles: controller.canReveal
        ? controller.openReceivedFiles
        : null,
  );
});
