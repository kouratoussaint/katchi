import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/share_group.dart';
import '../../core/notifications.dart';
import '../../core/services.dart';
import '../../network/groups/group_roster.dart';
import '../../network/local_network.dart';
import '../../network/pairing/pairing_models.dart';
import '../../network/transport/message_channel.dart';
import '../../security/device_identity.dart';
import '../../security/handshake.dart';
import '../../storage/local_store.dart';
import '../devices/devices_state.dart';
import '../devices/local_device.dart';
import '../pairing/pairing_state.dart';
import '../receive/receive_state.dart';

/// Réponse d'un appareil invité dans un groupe.
enum InviteAnswer { accepted, refused, unreachable, full }

/// Groupes de cet appareil : ceux qu'il a créés et ceux qu'il a rejoints.
///
/// Chaque liste de membres est signée par le créateur du groupe. Les appareils
/// d'un même groupe se la transmettent dès qu'ils se voient.
class GroupsController extends Notifier<List<ShareGroup>> {
  final _active = <String, GroupRoster>{};
  final _left = <String, GroupRoster>{};
  LocalDevice? _me;
  LocalStore? _store;

  /// État connu des groupes lors du dernier échange avec chaque appareil, et
  /// heure du dernier échec.
  final _synced = <String, String>{};
  final _tried = <String, DateTime>{};
  final _syncing = <String, Future<bool>>{};

  /// Appareils retirés d'un groupe, à prévenir.
  final _dismissed = <String>{};

  static const _retryAfter = Duration(seconds: 25);
  static const inviteTimeout = Duration(minutes: 2);

  @override
  List<ShareGroup> build() {
    _store = ref.watch(localStoreProvider).value;
    _me = ref.watch(localDeviceProvider).value;
    _active.clear();
    _left.clear();
    final me = _me;
    if (_store == null || me == null) return const [];
    final myId = fingerprintId(me.identity.fingerprint);
    for (final saved in _store!.groups()) {
      final roster = switch (jsonDecode(saved.roster)) {
        final Map<String, Object?> json => GroupRoster.read(json),
        _ => null,
      };
      // Une identité neuve n'est plus dans les groupes de l'ancienne.
      if (roster == null || !roster.group.contains(myId)) continue;
      (saved.state == GroupState.active ? _active : _left)[saved.id] = roster;
    }
    ref.listen(discoveryProvider, (_, _) => _look());
    return _groups;
  }

  List<ShareGroup> get _groups => [
    for (final roster in _active.values) roster.group,
  ];

  String? get _myId => switch (_me) {
    null => null,
    final me => fingerprintId(me.identity.fingerprint),
  };

  bool _isMine(GroupRoster roster) => roster.group.owner.id == _myId;

  ShareGroup? find(Object? id) => _active[id]?.group;

  /// Vrai si [peer] est membre d'un de ces groupes, empreinte vérifiée.
  bool knows(PairedDevice peer) => _active.values.any(
    (roster) => roster.group.members.any(
      (member) => constantTimeEquals(member.fingerprint, peer.fingerprint),
    ),
  );

  // Créer, quitter, retirer.

  Future<ShareGroup?> create(String rawName) async {
    final name = GroupRoster.cleanName(rawName);
    if (name == null) return null;
    await ref.read(localStoreProvider.future);
    final me = await ref.read(localDeviceProvider.future);
    final roster = GroupRoster.sign(
      me,
      id: GroupRoster.newId(),
      name: name,
      revision: 1,
    );
    _keep(roster);
    _listen();
    return roster.group;
  }

  /// Le créateur retire un appareil. Celui-ci l'apprend tout de suite s'il est
  /// là, sinon à son retour.
  void remove(String groupId, Device device) {
    _revise(
      groupId,
      (others) => others..removeWhere((m) => m.device.id == device.id),
    );
    _dismissed.add(device.id);
    _look();
  }

  /// Quitte un groupe, ou le supprime pour tous si cet appareil l'a créé.
  Future<void> leave(String groupId) async {
    final roster = _active.remove(groupId);
    if (roster == null) return;
    _left[groupId] = roster;
    _save(roster, GroupState.left);
    if (_invitation?.groupId == groupId) closeInvitation();
    state = _groups;
    final others = _isMine(roster)
        ? roster.group.members.skip(1)
        : roster.group.members.take(1);
    for (final member in others) {
      // Un départ précédent du même groupe, déjà dit, ne compte plus.
      _synced.remove(member.device.id);
    }
    await Future.wait([for (final member in others) sync(member.device)]);
  }

  /// Écoute tout de suite, sans attendre la prochaine ouverture : les autres
  /// doivent pouvoir partager.
  void _listen() {
    final receive = ref.read(receiveControllerProvider.notifier);
    if (!receive.isActive) unawaited(receive.start());
  }

  void _save(GroupRoster roster, GroupState saved) => _store?.saveGroup((
    id: roster.group.id,
    roster: jsonEncode(roster.toJson()),
    state: saved,
  ));

  void _keep(GroupRoster roster) {
    _left.remove(roster.group.id);
    _active[roster.group.id] = roster;
    _save(roster, GroupState.active);
    state = _groups;
    _look();
  }

  void _forget(String groupId) {
    final removed = _active.remove(groupId);
    _left.remove(groupId);
    _store?.removeGroup(groupId);
    if (removed != null) state = _groups;
  }

  GroupRoster? _revise(
    String groupId,
    List<GroupMember> Function(List<GroupMember> others) change,
  ) {
    final roster = _active[groupId];
    final me = _me;
    if (roster == null || me == null || !_isMine(roster)) return null;
    final next = GroupRoster.sign(
      me,
      id: groupId,
      name: roster.group.name,
      revision: roster.revision + 1,
      others: change([...roster.group.members.skip(1)]),
    );
    _keep(next);
    return next;
  }

  /// Ajoute [peer], ou met son nom à jour.
  GroupRoster _admit(String groupId, PairedDevice peer) {
    final roster = _active[groupId];
    if (roster == null || !_isMine(roster)) {
      throw const PairingException(PairingFailure.qrExpired);
    }
    final known = roster.group.members
        .where((m) => m.device.id == peer.device.id)
        .firstOrNull;
    if (known != null && known.device.name == peer.device.name) return roster;
    if (known == null && roster.group.members.length >= ShareGroup.maxMembers) {
      throw const PairingException(PairingFailure.groupFull);
    }
    final member = GroupMember(
      device: peer.device,
      fingerprint: peer.fingerprint,
    );
    return _revise(
      groupId,
      (others) => known == null
          ? [...others, member]
          : [
              for (final other in others)
                other.device.id == peer.device.id ? member : other,
            ],
    )!;
  }

  // Code affiché par le créateur.

  GroupInvitation? _invitation;

  /// Invitation du groupe à l'écran, renouvelée avant la fin.
  GroupInvitation openInvitation(String groupId) {
    final now = ref.read(clockProvider)();
    final current = _invitation;
    if (current != null &&
        current.groupId == groupId &&
        current.expiresAt.difference(now) > const Duration(minutes: 2)) {
      return current;
    }
    return _invitation = GroupInvitation(groupId: groupId, now: now);
  }

  /// Plus personne n'entre avec un code qui n'est plus affiché.
  void closeInvitation() => _invitation = null;

  /// Entre dans le groupe dont le code vient d'être scanné. Rend son créateur.
  Future<PairedDevice> join(QrPayload payload) async {
    final (groupId, _) = payload.group!;
    final me = await ref.read(localDeviceProvider.future);
    await ref.read(localStoreProvider.future);
    // D'abord : le créateur saura où retrouver cet appareil.
    final receive = ref.read(receiveControllerProvider.notifier);
    if (!receive.isActive) await receive.start();
    PairingException? failure;
    final client = ref.read(pairingClientProvider);
    for (final address in payload.addresses) {
      final MessageChannel channel;
      try {
        channel = await client.openGroup(
          me,
          address: address,
          port: payload.port,
          expected: payload.fingerprint,
          secret: payload.secret,
        );
      } on PairingException catch (error) {
        if (failure?.failure != PairingFailure.wrongIdentity) failure = error;
        continue;
      }
      try {
        _checkOpen();
        channel.send({'t': 'entrer', 'groupe': groupId, 'port': ?_port});
        final answer = await channel.receive();
        _checkOpen();
        final roster = _expectRoster(answer, groupId);
        if (!constantTimeEquals(roster.ownerFingerprint, payload.fingerprint)) {
          throw const PairingException(PairingFailure.wrongIdentity);
        }
        _keep(roster);
        final owner = PairedDevice(
          device: roster.group.owner,
          fingerprint: roster.ownerFingerprint,
          route: (address, payload.port),
        );
        ref.read(discoveryControllerProvider.notifier).remember(owner);
        return owner;
      } on PairingException {
        rethrow;
      } on Object {
        throw const PairingException(PairingFailure.interrupted);
      } finally {
        await channel.close();
      }
    }
    throw failure ?? const PairingException(PairingFailure.unreachable);
  }

  GroupRoster _expectRoster(Map<String, Object?> message, Object? groupId) {
    if (message['t'] == 'error') {
      throw PairingException(
        PairingFailure.values.asNameMap()[message['code']] ??
            PairingFailure.interrupted,
      );
    }
    final roster = message['t'] == 'liste' ? GroupRoster.read(message) : null;
    if (roster == null ||
        roster.group.id != groupId ||
        !roster.group.contains(_myId ?? '')) {
      throw const PairingException(PairingFailure.incompatible);
    }
    return roster;
  }

  // Invitation envoyée à un appareil visible.

  /// Propose à un appareil déjà relié d'entrer dans le groupe.
  Future<InviteAnswer> invite(String groupId, Device device) async {
    final roster = _active[groupId];
    final paired = _peer(device.id);
    if (roster == null || paired == null) return InviteAnswer.unreachable;
    if (roster.group.members.length >= ShareGroup.maxMembers) {
      return InviteAnswer.full;
    }
    final channel = await _reach(device, paired.fingerprint);
    if (channel == null) return InviteAnswer.unreachable;
    if (!ref.mounted) {
      unawaited(channel.close());
      return InviteAnswer.unreachable;
    }
    try {
      channel.send({
        't': 'inviter',
        'groupe': groupId,
        'nom': roster.group.name,
        'membres': roster.group.members.length,
      });
      final answer = await channel.receive(
        timeout: inviteTimeout + const Duration(seconds: 10),
      );
      _checkOpen();
      if (answer['t'] == 'non') return InviteAnswer.refused;
      if (answer['t'] != 'oui') return InviteAnswer.unreachable;
      _remember(paired, channel.remoteAddress, answer['port']);
      final next = _admit(
        groupId,
        PairedDevice(device: device, fingerprint: paired.fingerprint),
      );
      channel.send({'t': 'liste', ...next.toJson()});
      return InviteAnswer.accepted;
    } on PairingException catch (error) {
      return error.failure == PairingFailure.groupFull
          ? InviteAnswer.full
          : InviteAnswer.unreachable;
    } on Object {
      return InviteAnswer.unreachable;
    } finally {
      await channel.close();
    }
  }

  // Côté qui répond.

  /// Appelé par le serveur pour chaque session de groupe authentifiée.
  Future<void> serve(
    MessageChannel channel,
    PairedDevice peer,
    bool Function(List<int> secret) knowsSecret,
  ) async {
    final first = await channel.receive();
    if (!ref.mounted || _me == null) return;
    switch (first['t']) {
      case 'entrer':
        final invitation = _invitation;
        final groupId = first['groupe'];
        if (invitation == null ||
            !invitation.admits(
              groupId,
              knowsSecret,
              ref.read(clockProvider)(),
            )) {
          throw const PairingException(PairingFailure.qrExpired);
        }
        final roster = _admit(invitation.groupId, peer);
        _remember(peer, peer.route!.$1, first['port']);
        channel.send({'t': 'liste', ...roster.toJson()});
      case 'inviter':
        await _answerInvite(channel, peer, first);
      case 'point':
        await _exchange(channel, peer, first);
      default:
        throw const PairingException(PairingFailure.incompatible);
    }
  }

  Future<void> _answerInvite(
    MessageChannel channel,
    PairedDevice peer,
    Map<String, Object?> invite,
  ) async {
    // Seulement quelqu'un déjà relié : un inconnu ne peut rien afficher ici.
    final known = _peer(peer.device.id);
    final groupId = invite['groupe'];
    final name = switch (invite['nom']) {
      final String raw => GroupRoster.cleanName(raw),
      _ => null,
    };
    if (known == null ||
        !constantTimeEquals(known.fingerprint, peer.fingerprint) ||
        !GroupRoster.isValidId(groupId) ||
        name == null) {
      throw const PairingException(PairingFailure.refused);
    }
    final accepted =
        _active.containsKey(groupId) ||
        await ref
            .read(groupInviteProvider.notifier)
            .ask(
              GroupInvite(
                from: peer.device,
                name: name,
                members: switch (invite['membres']) {
                  final int count when count > 0 => count,
                  _ => 1,
                },
              ),
              gone: channel.closed,
            );
    if (!accepted) return channel.send({'t': 'non'});
    _checkOpen();
    channel.send({'t': 'oui', 'port': ?_port});
    final answer = await channel.receive();
    _checkOpen();
    final roster = _expectRoster(answer, groupId);
    if (!constantTimeEquals(roster.ownerFingerprint, peer.fingerprint)) {
      throw const PairingException(PairingFailure.wrongIdentity);
    }
    _keep(roster);
    _listen();
  }

  /// KATCHI se ferme pendant une attente : plus rien à faire.
  void _checkOpen() {
    if (!ref.mounted) {
      throw const PairingException(PairingFailure.interrupted);
    }
  }

  // Mise à jour entre membres.

  int? get _port => switch (ref.read(receiveStateProvider)) {
    ReceiveReady(:final port) => port,
    _ => null,
  };

  void _remember(PairedDevice peer, String address, Object? port) {
    if (port is! int || !isValidPort(port) || !isLocalAddress(address)) return;
    ref
        .read(discoveryControllerProvider.notifier)
        .remember(
          PairedDevice(
            device: peer.device,
            fingerprint: peer.fingerprint,
            route: (address, port),
          ),
        );
  }

  /// Groupes partagés avec cet appareil, et leur version.
  Map<String, Object?> _known(String deviceId) => {
    for (final MapEntry(:key, value: roster) in _active.entries)
      if (roster.group.contains(deviceId)) key: roster.revision,
  };

  String _signature(String deviceId) => jsonEncode([
    _known(deviceId),
    [
      for (final MapEntry(:key, value: roster) in _left.entries)
        if (roster.group.contains(deviceId)) key,
    ],
  ]);

  /// Un membre est visible : lui dire ce qui a changé, et l'apprendre de lui.
  void _look() {
    if (_me == null) return;
    final discovery = ref.read(discoveryProvider);
    if (discovery is! DiscoveryResults) return;
    final now = ref.read(clockProvider)();
    for (final device in discovery.devices) {
      final signature = _signature(device.id);
      final shares = signature != '[{},[]]' || _dismissed.contains(device.id);
      final tried = _tried[device.id];
      if (!shares ||
          _syncing.containsKey(device.id) ||
          (_synced[device.id] == signature &&
              !_dismissed.contains(device.id)) ||
          (tried != null && now.difference(tried).abs() < _retryAfter)) {
        continue;
      }
      unawaited(sync(device));
    }
  }

  /// Appareil relié, ou membre d'un groupe commun.
  PairedDevice? _peer(String deviceId) {
    final paired = ref.read(pairedDevicesProvider)[deviceId];
    if (paired != null) return paired;
    for (final roster in _active.values) {
      for (final GroupMember(:device, :fingerprint) in roster.group.members) {
        if (device.id == deviceId) {
          return PairedDevice(device: device, fingerprint: fingerprint);
        }
      }
    }
    return null;
  }

  Uint8List? _fingerprintOf(String deviceId) =>
      [..._active.values, ..._left.values]
          .expand((roster) => roster.group.members)
          .where((member) => member.device.id == deviceId)
          .firstOrNull
          ?.fingerprint;

  /// Vrai si l'échange a pu se faire.
  Future<bool> sync(Device device) =>
      _syncing[device.id] ??= _sync(device).then((done) {
        unawaited(_syncing.remove(device.id));
        if (!ref.mounted) return done;
        if (done) {
          _tried.remove(device.id);
        } else {
          _tried[device.id] = ref.read(clockProvider)();
          if (_fingerprintOf(device.id) == null) _dismissed.remove(device.id);
        }
        // Un changement fait pendant l'échange part tout de suite après.
        _look();
        return done;
      });

  Future<bool> _sync(Device device) async {
    // Un appareil qui vient d'être retiré n'est plus dans aucune liste.
    final fingerprint =
        _fingerprintOf(device.id) ??
        ref
            .read(discoveryControllerProvider.notifier)
            .routes(device.id)
            .firstOrNull
            ?.fingerprint;
    if (fingerprint == null) return false;
    final channel = await _reach(device, fingerprint);
    if (channel == null || !ref.mounted) return false;
    try {
      await _exchange(
        channel,
        PairedDevice(
          device: device,
          fingerprint: fingerprint,
          route: (channel.remoteAddress, 0),
        ),
      );
      if (!ref.mounted) return true;
      if (_fingerprintOf(device.id) != null) {
        ref.read(doubtedProvider.notifier).clear(device.id);
      }
      return true;
    } on Object {
      return false;
    } finally {
      await channel.close();
    }
  }

  Future<MessageChannel?> _reach(Device device, List<int> expected) async {
    final me = await ref.read(localDeviceProvider.future);
    if (!ref.mounted) return null;
    final routes = ref
        .read(discoveryControllerProvider.notifier)
        .routes(device.id);
    final client = ref.read(pairingClientProvider);
    for (final route in routes) {
      try {
        return await client.openGroup(
          me,
          address: route.address,
          port: route.port,
          expected: expected,
        );
      } on PairingException {
        continue;
      }
    }
    return null;
  }

  /// Les deux côtés disent où ils en sont, puis chacun envoie ce qui manque à
  /// l'autre. [first] est le message de celui qui a appelé.
  Future<void> _exchange(
    MessageChannel channel,
    PairedDevice peer, [
    Map<String, Object?>? first,
  ]) async {
    final id = peer.device.id;
    // Retiré pendant l'échange, il faudra le lui redire.
    _dismissed.remove(id);
    _refreshMyName();
    final told = _signature(id);
    channel.send({
      't': 'point',
      'port': ?_port,
      'groupes': _known(id),
      // Seul le créateur peut retirer quelqu'un : c'est à lui de le savoir.
      'quittés': [
        for (final MapEntry(:key, value: roster) in _left.entries)
          if (roster.group.owner.id == id) key,
      ],
    });
    final theirs = first ?? await channel.receive();
    _checkOpen();
    // Un groupe quitté pendant l'attente n'est pas dans ce qui vient d'être dit.
    final upToDate = _signature(id) == told;
    if (theirs['t'] != 'point') throw const ChannelException('groupe');
    // Un inconnu peut se présenter, mais rien de lui n'est retenu.
    if (_peer(id) != null) _remember(peer, peer.route!.$1, theirs['port']);
    final known = switch (theirs['groupes']) {
      final Map<String, Object?> groups => groups,
      _ => const <String, Object?>{},
    };
    if (theirs['quittés'] case final List<Object?> gone) {
      for (final groupId in gone) {
        final roster = _active[groupId];
        if (roster == null || !_isMine(roster) || !roster.group.contains(id)) {
          continue;
        }
        _revise(
          roster.group.id,
          (others) => others..removeWhere((m) => m.device.id == id),
        );
      }
    }
    for (final MapEntry(key: groupId, value: roster) in [..._active.entries]) {
      if (_isMine(roster) && roster.group.contains(id)) {
        // Son nom a pu changer.
        _admit(groupId, peer);
      }
    }
    final signature = _signature(id);
    for (final MapEntry(key: groupId, value: roster) in _active.entries) {
      final version = known[groupId];
      if (!roster.group.contains(id) ||
          (version is int && version >= roster.revision)) {
        continue;
      }
      channel.send({'t': 'liste', ...roster.toJson()});
    }
    final routes = ref.read(discoveryControllerProvider.notifier);
    channel.send({
      't': 'fin',
      'retirés': [
        for (final groupId in known.keys)
          if (_ended(groupId, id)) groupId,
      ],
      // Certains réseaux empêchent de se trouver tout seul.
      'proches': [
        for (final member in _companions(id))
          if (routes.routes(member.device.id).firstOrNull case final route?)
            [member.device.id, route.address, route.port],
      ],
    });
    while (true) {
      final message = await channel.receive();
      if (!ref.mounted) return;
      switch (message['t']) {
        case 'liste':
          final roster = GroupRoster.read(message);
          if (roster != null) _learn(roster);
        case 'fin':
          _finish(peer, message);
          // Autre chose a changé entre-temps : un nouvel échange le dira.
          if (upToDate && _signature(id) == signature) {
            _synced[id] = signature;
          }
          return;
        default:
          throw const ChannelException('groupe');
      }
    }
  }

  /// Autres membres des groupes partagés avec cet appareil.
  Iterable<GroupMember> _companions(String deviceId) => {
    for (final roster in _active.values)
      if (roster.group.contains(deviceId))
        for (final member in roster.group.members)
          if (member.device.id != deviceId && member.device.id != _myId)
            member.device.id: member,
  }.values;

  /// Vrai si ce groupe, créé ici, ne compte plus cet appareil.
  bool _ended(String groupId, String deviceId) {
    final left = _left[groupId];
    if (left != null) return _isMine(left);
    final roster = _active[groupId];
    return roster != null &&
        _isMine(roster) &&
        !roster.group.contains(deviceId);
  }

  void _finish(PairedDevice peer, Map<String, Object?> end) {
    if (end['retirés'] case final List<Object?> gone) {
      for (final groupId in gone) {
        final roster = _active[groupId];
        // La parole d'un simple membre ne suffit pas.
        if (roster != null && roster.group.owner.id == peer.device.id) {
          _forget(roster.group.id);
        }
      }
    }
    if (end['proches'] case final List<Object?> near) {
      final companions = {
        for (final member in _companions(peer.device.id))
          member.device.id: member,
      };
      for (final entry in near) {
        if (entry case [final String id, final String address, final int port]
            when companions[id] != null) {
          final member = companions[id]!;
          _remember(
            PairedDevice(
              device: member.device,
              fingerprint: member.fingerprint,
            ),
            address,
            port,
          );
        }
      }
    }
  }

  /// Liste plus récente, venue d'un membre quelconque.
  void _learn(GroupRoster roster) {
    final current = _active[roster.group.id];
    if (current == null ||
        _isMine(current) ||
        roster.revision <= current.revision ||
        !constantTimeEquals(
          current.ownerFingerprint,
          roster.ownerFingerprint,
        )) {
      return;
    }
    if (roster.group.contains(_myId!)) {
      _keep(roster);
    } else {
      _forget(roster.group.id);
    }
  }

  void _refreshMyName() {
    for (final MapEntry(key: groupId, value: roster) in [..._active.entries]) {
      if (_isMine(roster) && roster.group.owner.name != _me!.name) {
        _revise(groupId, (others) => others);
      }
    }
  }
}

final groupsControllerProvider =
    NotifierProvider<GroupsController, List<ShareGroup>>(GroupsController.new);

final groupsProvider = Provider<List<ShareGroup>>(
  (ref) => ref.watch(groupsControllerProvider),
);

/// Identifiant de cet appareil, nul pendant le chargement.
final myIdProvider = Provider<String?>(
  (ref) => switch (ref.watch(localDeviceProvider).value) {
    null => null,
    final me => fingerprintId(me.identity.fingerprint),
  },
);

/// Appareils à qui parler sans nouveau code : reliés un par un, ou membres d'un
/// même groupe.
final knownPeersProvider = Provider<Map<String, PairedDevice>>((ref) {
  final me = ref.watch(myIdProvider);
  final doubted = ref.watch(doubtedProvider);
  return {
    for (final group in ref.watch(groupsProvider))
      for (final member in group.members)
        if (member.device.id != me && !doubted.contains(member.device.id))
          member.device.id: PairedDevice(
            device: member.device,
            fingerprint: member.fingerprint,
          ),
    ...ref.watch(pairedDevicesProvider),
  };
});

/// Membres qui ne reconnaissent plus cet appareil : un code sera demandé.
class DoubtedController extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void add(String id) => state = {...state, id};

  /// Un échange de groupe a réussi : l'autre connaît de nouveau cet appareil.
  void clear(String id) {
    if (state.contains(id)) state = {...state}..remove(id);
  }
}

final doubtedProvider = NotifierProvider<DoubtedController, Set<String>>(
  DoubtedController.new,
);

/// Quelqu'un propose d'entrer dans son groupe.
class GroupInvite {
  const GroupInvite({
    required this.from,
    required this.name,
    required this.members,
  });

  final Device from;
  final String name;
  final int members;
}

class GroupInviteController extends Notifier<GroupInvite?> {
  Completer<bool>? _answer;

  @override
  GroupInvite? build() => null;

  /// Faux sans réponse, si l'autre renonce, ou si une question est déjà posée.
  Future<bool> ask(GroupInvite invite, {required Future<void> gone}) async {
    if (state != null) throw const PairingException(PairingFailure.busy);
    final answer = _answer = Completer<bool>();
    state = invite;
    if (!ref.read(appVisibleProvider)()) {
      unawaited(
        ref
            .read(notificationsProvider)
            .show(
              KatchiNotification.request,
              '${invite.from.name} vous invite',
              'Groupe ${invite.name}. Touchez pour répondre.',
            ),
      );
    }
    try {
      return await Future.any([answer.future, gone.then((_) => false)])
          .timeout(GroupsController.inviteTimeout, onTimeout: () => false);
    } finally {
      _answer = null;
      if (ref.mounted) {
        state = null;
        unawaited(
          ref.read(notificationsProvider).dismiss(KatchiNotification.request),
        );
      }
    }
  }

  void answer({required bool accepted}) {
    final answer = _answer;
    if (answer != null && !answer.isCompleted) answer.complete(accepted);
  }
}

final groupInviteProvider =
    NotifierProvider<GroupInviteController, GroupInvite?>(
      GroupInviteController.new,
    );
