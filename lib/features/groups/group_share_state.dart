import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/models/share_group.dart';
import '../../core/models/transfer.dart';
import '../../core/notifications.dart';
import '../../core/services.dart';
import '../../network/pairing/pairing_client.dart';
import '../../network/transport/message_channel.dart';
import '../../storage/outgoing_files.dart';
import '../../transfer/engine/send_task.dart';
import '../../transfer/engine/transfer_task.dart';
import '../devices/devices_state.dart';
import '../history/history_state.dart';
import '../transfers/transfers_state.dart';
import 'groups_state.dart';

/// Où en est un membre du groupe.
enum MemberStage {
  /// Pas encore joignable : servi dès qu'il arrive.
  absent,

  /// La demande est affichée chez lui.
  asked,
  receiving,

  /// Perdu de vue en cours de route : la suite reprendra seule.
  interrupted,
  done,
  refused,

  /// La demande est restée sans réponse.
  silent,
  stopped,
  failed;

  bool get isActive => this == receiving || this == interrupted;

  /// Plus rien n'arrivera sans un nouveau geste.
  bool get isOver => index >= done.index;
}

class MemberProgress {
  const MemberProgress({
    required this.device,
    this.stage = MemberStage.absent,
    this.bytes = 0,
    this.failure,
  });

  final Device device;
  final MemberStage stage;

  /// Octets bien arrivés chez lui.
  final int bytes;
  final TransferFailure? failure;
}

/// Partage ouvert avec un groupe. Toutes les valeurs viennent du moteur.
class GroupShare {
  const GroupShare({
    required this.group,
    required this.items,
    required this.totalBytes,
    required this.members,
    required this.startedAt,
  });

  final ShareGroup group;
  final List<FileItem> items;
  final int totalBytes;
  final List<MemberProgress> members;
  final DateTime startedAt;

  int count(MemberStage stage) =>
      members.where((member) => member.stage == stage).length;

  bool get isActive => members.any((member) => member.stage.isActive);

  /// Vrai si plus personne n'attend quoi que ce soit.
  bool get isOver => members.every((member) => member.stage.isOver);

  bool get isComplete => count(MemberStage.done) == members.length;

  /// Part arrivée, parmi ceux qui reçoivent ou vont recevoir.
  double get progress {
    final counted = [
      for (final member in members)
        if (!member.stage.isOver || member.stage == MemberStage.done) member,
    ];
    if (counted.isEmpty) return 0;
    if (totalBytes == 0) return count(MemberStage.done) / counted.length;
    final done = counted.fold(0, (sum, member) => sum + member.bytes);
    return (done / (totalBytes * counted.length)).clamp(0.0, 1.0);
  }

  GroupShare withMember(MemberProgress next) => GroupShare(
    group: group,
    items: items,
    totalBytes: totalBytes,
    startedAt: startedAt,
    members: [
      for (final member in members)
        member.device.id == next.device.id ? next : member,
    ],
  );
}

/// Envoie les mêmes fichiers à tous les membres d'un groupe, chacun à son
/// rythme et avec son propre accord. Les absents sont servis à leur arrivée,
/// tant que le partage reste ouvert.
class GroupShareController extends Notifier<GroupShare?> {
  List<SourceFile> _sources = const [];
  final _tasks = <String, SendTask>{};
  final _runs = <String, Future<void>>{};

  /// Envois arrêtés avant la fin, à continuer.
  final _again = <String, String>{};
  final _retryAt = <String, DateTime>{};
  final _strange = <String, int>{};
  Timer? _tick;
  bool _closing = false;
  bool _recorded = false;

  static const _retryAfter = Duration(seconds: 10);
  static const _maxStrange = 3;

  @override
  GroupShare? build() {
    ref.listen(discoveryProvider, (_, _) => _look());
    ref.onDispose(() {
      _tick?.cancel();
      for (final task in _tasks.values) {
        task.cancel();
      }
    });
    return null;
  }

  /// Faux si un autre partage de groupe est encore ouvert.
  Future<bool> start(ShareGroup group, List<OutgoingItem> items) async {
    if (state?.isOver ?? false) await close();
    if (state != null || items.isEmpty) return false;
    final myId = ref.read(myIdProvider);
    final sources = _sources = mergeOutgoing(items);
    _again.clear();
    _retryAt.clear();
    _strange.clear();
    _closing = _recorded = false;
    state = GroupShare(
      group: group,
      items: [for (final outgoing in items) outgoing.item],
      totalBytes: SendTask(files: sources).totalBytes,
      startedAt: ref.read(clockProvider)(),
      members: [
        for (final member in group.members)
          if (member.device.id != myId) MemberProgress(device: member.device),
      ],
    );
    unawaited(ref.read(notificationsProvider).prepare());
    final discovery = ref.read(discoveryControllerProvider.notifier);
    if (!discovery.isActive) unawaited(discovery.start());
    _tick = Timer.periodic(const Duration(seconds: 2), (_) => _look());
    _look();
    return true;
  }

  MemberProgress? _member(String id) =>
      state?.members.where((member) => member.device.id == id).firstOrNull;

  void _set(
    String id,
    MemberStage stage, {
    int? bytes,
    TransferFailure? failure,
  }) {
    final member = _member(id);
    if (member == null) return;
    state = state!.withMember(
      MemberProgress(
        device: member.device,
        stage: stage,
        bytes: bytes ?? member.bytes,
        failure: failure,
      ),
    );
  }

  /// Sert chaque membre attendu qui répond.
  void _look() {
    final share = state;
    if (share == null || _closing) return;
    final discovery = ref.read(discoveryControllerProvider.notifier);
    final now = ref.read(clockProvider)();
    for (final MemberProgress(:device, :stage) in share.members) {
      final retryAt = _retryAt[device.id];
      if (stage != MemberStage.absent ||
          _runs.containsKey(device.id) ||
          (retryAt != null && now.isBefore(retryAt)) ||
          discovery.routes(device.id).isEmpty) {
        continue;
      }
      _runs[device.id] = _serve(share.group, device).whenComplete(() {
        _runs.remove(device.id);
        if (ref.mounted) _settle();
      });
    }
  }

  Future<void> _serve(ShareGroup group, Device device) async {
    final id = device.id;
    final fingerprint = group.members
        .firstWhere((member) => member.device.id == id)
        .fingerprint;
    // Il doit savoir que cet appareil est dans le groupe.
    await ref.read(groupsControllerProvider.notifier).sync(device);
    if (!ref.mounted || _closing) return;
    final task = _tasks[id] = SendTask(
      files: _sources,
      again: _again[id],
      group: group.id,
      newHash: ref.read(fileHashProvider),
    );
    final activity = ref.read(activityProvider);
    final asked = Stopwatch();
    var stage = MemberStage.absent;
    int? shown;
    final updates = task.updates.listen((update) {
      if (!ref.mounted) return;
      final next = switch (update.status) {
        TransferStatus.waitingForApproval => MemberStage.asked,
        TransferStatus.interrupted => MemberStage.interrupted,
        _ => MemberStage.receiving,
      };
      if (next == MemberStage.asked) asked.start();
      if (next.isActive) activity.begin(this, 'Partage avec ${group.name}');
      final total = task.totalBytes;
      final percent = total == 0 ? 0 : update.transferredBytes * 100 ~/ total;
      // Une fois par centième, pas à chaque mesure.
      if (next == stage && percent == shown) return;
      stage = next;
      shown = percent;
      _set(id, next, bytes: update.transferredBytes);
      if (state case final share? when next.isActive) {
        activity.progress(
          this,
          (share.progress * 100).floor(),
          '${share.count(MemberStage.done)} sur ${share.members.length} ont '
          'tout reçu',
        );
      }
    });
    var end = const TransferStopped(TransferOutcome.completed);
    try {
      ReachableDevice? last;
      Future<MessageChannel> connect() => openPeer(
        ref,
        device,
        fingerprint: fingerprint,
        last: last,
        onRoute: (route) => last = route,
      );
      await task.run(await task.guard(connect()), reconnect: connect);
    } on Object catch (error) {
      end = task.translate(error);
    }
    unawaited(updates.cancel());
    _tasks.remove(id);
    if (!ref.mounted) return;
    final token = task.token ?? task.again;
    if (token != null) _again[id] = token;
    void later() {
      _retryAt[id] = ref.read(clockProvider)().add(_retryAfter);
      _set(id, MemberStage.absent);
    }

    switch (end) {
      case TransferStopped(outcome: TransferOutcome.completed):
        _set(id, MemberStage.done, bytes: task.totalBytes);
      case TransferStopped(outcome: TransferOutcome.refused):
        final waited = asked.elapsed + const Duration(seconds: 5);
        _set(
          id,
          waited < groupApprovalTimeout
              ? MemberStage.refused
              : MemberStage.silent,
        );
      case TransferStopped(outcome: TransferOutcome.cancelled):
        _set(id, MemberStage.stopped);
      case TransferStopped(
        failure: TransferFailure.unreachable ||
            TransferFailure.connectionLost ||
            TransferFailure.busy ||
            TransferFailure.expired,
      ):
        later();
      case TransferStopped(failure: TransferFailure.notPaired)
          when (_strange[id] = (_strange[id] ?? 0) + 1) < _maxStrange:
        // La liste du groupe ne lui est peut-être pas encore parvenue.
        later();
      case TransferStopped(:final failure):
        _set(id, MemberStage.failed, failure: failure);
    }
  }

  /// Après chaque fin d'envoi : relâche l'appareil, prévient, enregistre.
  void _settle() {
    final share = state;
    if (share == null) return;
    if (!share.isActive) ref.read(activityProvider).end(this);
    if (!share.isOver) return;
    _tick?.cancel();
    if (share.isComplete) _record(share);
    if (_closing || ref.read(appVisibleProvider)()) return;
    unawaited(
      ref
          .read(notificationsProvider)
          .show(
            KatchiNotification.result,
            share.isComplete
                ? 'Tout le monde a tout reçu'
                : 'Partage avec ${share.group.name} terminé',
            '${share.count(MemberStage.done)} sur ${share.members.length}, '
            '${formatBytes(share.totalBytes)}',
          ),
    );
  }

  /// Redemande à un membre qui a refusé, n'a pas répondu ou a échoué.
  void retry(Device device) {
    final member = _member(device.id);
    if (member == null ||
        !member.stage.isOver ||
        member.stage == MemberStage.done) {
      return;
    }
    _retryAt.remove(device.id);
    _strange.remove(device.id);
    _set(device.id, MemberStage.absent);
    if (!(_tick?.isActive ?? false)) {
      _tick = Timer.periodic(const Duration(seconds: 2), (_) => _look());
    }
    _look();
  }

  /// Arrête ce qui reste, prévient les autres et referme le partage.
  Future<void> close() async {
    final share = state;
    if (share == null || _closing) return;
    _closing = true;
    _tick?.cancel();
    for (final task in [..._tasks.values]) {
      task.cancel();
    }
    await Future.wait([..._runs.values])
        .timeout(const Duration(seconds: 5), onTimeout: () => const []);
    if (!ref.mounted) return;
    ref.read(activityProvider).end(this);
    _record(state ?? share);
    _sources = const [];
    state = null;
  }

  /// Une seule ligne dans la liste des partages pour tout le groupe.
  void _record(GroupShare share) {
    if (_recorded) return;
    _recorded = true;
    final done = share.count(MemberStage.done);
    final now = ref.read(clockProvider)();
    final files = _sources.where((source) => !source.entry.isFolder).length;
    final record = TransferRecord(
      direction: TransferDirection.send,
      peerName: '${share.group.name}, $done sur ${share.members.length}',
      outcome: done > 0
          ? TransferOutcome.completed
          : share.members.every((m) => m.stage == MemberStage.refused)
          ? TransferOutcome.refused
          : TransferOutcome.cancelled,
      fileCount: files,
      bytes: share.totalBytes,
      startedAt: share.startedAt,
      finishedAt: now,
      keptFiles: done > 0 ? files : 0,
      items: [
        for (final item in share.items)
          SharedItem(
            name: item.name,
            kind: item.kind,
            bytes: item.bytes,
            childCount: item.childCount,
            doneAt: done > 0 ? now : null,
          ),
      ],
    );
    unawaited(ref.read(historyControllerProvider.notifier).add(record));
  }
}

final groupShareControllerProvider =
    NotifierProvider<GroupShareController, GroupShare?>(
      GroupShareController.new,
    );

final groupShareProvider = Provider<GroupShare?>(
  (ref) => ref.watch(groupShareControllerProvider),
);

/// Actions du partage de groupe, remplaçables dans le catalogue.
class GroupShareActions {
  const GroupShareActions({required this.retry, required this.close});

  final void Function(Device device) retry;
  final Future<void> Function() close;
}

final groupShareActionsProvider = Provider<GroupShareActions>((ref) {
  final controller = ref.watch(groupShareControllerProvider.notifier);
  return GroupShareActions(retry: controller.retry, close: controller.close);
});
