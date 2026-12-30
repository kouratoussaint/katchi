import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../app/router.dart';
import '../../core/models/device.dart';
import '../../core/models/share_group.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../../network/pairing/pairing_models.dart';
import '../devices/devices_state.dart';
import '../pairing/pairing_state.dart';
import '../receive/hotspot_state.dart';
import '../receive/receive_page.dart';
import '../receive/receive_state.dart';
import '../send/send_state.dart';
import 'groups_state.dart';

/// Un groupe : qui en fait partie, comment y entrer, et partager.
class GroupPage extends ConsumerStatefulWidget {
  const GroupPage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<GroupPage> createState() => _GroupPageState();
}

class _GroupPageState extends ConsumerState<GroupPage> {
  bool _visible = false;
  Timer? _renewal;

  /// Appareil dont on attend la réponse.
  String? _inviting;

  /// Encore utile quand la page se ferme.
  late final GroupsController _groups;

  ShareGroup? get _group => ref
      .read(groupsProvider)
      .where((group) => group.id == widget.id)
      .firstOrNull;

  bool get _mine => _group?.owner.id == ref.read(myIdProvider);

  @override
  void initState() {
    super.initState();
    _groups = ref.read(groupsControllerProvider.notifier);
    ref.listenManual(groupsProvider, (before, now) {
      int count(List<ShareGroup>? groups) =>
          groups
              ?.where((group) => group.id == widget.id)
              .firstOrNull
              ?.members
              .length ??
          0;
      if (_visible && count(before) > 0 && count(now) > count(before)) {
        ref.read(playSoundProvider)(KatchiSound.found);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _renewal?.cancel();
      if (!_visible) return _groups.closeInvitation();
      if (!_mine) return;
      // Faire entrer quelqu'un demande d'être joignable, et de le voir.
      final state = ref.read(receiveStateProvider);
      if (state is ReceiveInactive || state is ReceiveNoNetwork) {
        ref.read(receiveActionsProvider)?.start();
      }
      if (ref.read(discoveryProvider) is DiscoveryIdle) {
        ref.read(deviceActionsProvider)?.search();
      }
      _renewal = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted) setState(() {});
      });
    });
  }

  @override
  void dispose() {
    _renewal?.cancel();
    _groups.closeInvitation();
    super.dispose();
  }

  void _share() {
    ref.read(sendTargetControllerProvider.notifier).chooseGroup(widget.id);
    ref.read(sendTabProvider.notifier).show(SendTab.all);
    announceSection(ref, AppDestination.send);
    final packed = ref.read(sendSelectionProvider).checked.isNotEmpty;
    context.go(packed ? AppRoutes.bag : AppDestination.send.path);
  }

  Future<void> _leave(ShareGroup group) async {
    final mine = _mine;
    final confirmed = await confirmAction(
      context,
      title: mine
          ? 'Supprimer ${group.name}\u00A0?'
          : 'Quitter ${group.name}\u00A0?',
      message: mine
          ? 'Le groupe disparaîtra aussi chez les autres. Les fichiers déjà '
                'reçus restent.'
          : 'Vous ne recevrez plus ses partages. Les fichiers déjà reçus '
                'restent.',
      confirmLabel: mine ? 'Supprimer' : 'Quitter',
      cancelLabel: 'Garder',
    );
    if (!confirmed || !mounted) return;
    ref.read(playSoundProvider)(KatchiSound.unpick);
    context.go(AppRoutes.groups);
    await _groups.leave(group.id);
  }

  Future<void> _remove(ShareGroup group, Device device) async {
    final confirmed = await confirmAction(
      context,
      title: 'Retirer ${device.name}\u00A0?',
      message: 'Cet appareil ne recevra plus les partages de ${group.name}.',
      confirmLabel: 'Retirer',
      cancelLabel: 'Garder',
    );
    if (!confirmed) return;
    ref.read(playSoundProvider)(KatchiSound.unpick);
    _groups.remove(group.id, device);
  }

  Future<void> _add(Device device) async {
    if (!ref.read(pairedIdsProvider).contains(device.id)) {
      final pairing = ref.read(pairingControllerProvider.notifier);
      await pairing.pairWithDevice(device);
      if (!mounted || !ref.read(pairedIdsProvider).contains(device.id)) return;
      await pairing.closed;
      if (!mounted) return;
    }
    setState(() => _inviting = device.id);
    final answer = await _groups.invite(widget.id, device);
    if (!mounted) return;
    setState(() => _inviting = null);
    final problem = switch (answer) {
      InviteAnswer.accepted => null,
      InviteAnswer.refused => '${device.name} n’a pas accepté.',
      InviteAnswer.full => PairingFailure.groupFull.message,
      InviteAnswer.unreachable =>
        'Je n’arrive pas à joindre ${device.name}. KATCHI doit y être ouvert '
            'et à jour.',
    };
    if (problem == null) return;
    ref.read(playSoundProvider)(KatchiSound.no);
    showNotice(context, problem);
  }

  @override
  Widget build(BuildContext context) {
    final group = ref
        .watch(groupsProvider)
        .where((group) => group.id == widget.id)
        .firstOrNull;
    void back() => context.go(AppRoutes.groups);
    if (group == null) {
      return KatchiPage(
        title: 'Groupe',
        onBack: back,
        children: const [
          Moment(
            pose: TchiPose.sad,
            title: 'Ce groupe n’est plus là',
            message: 'Il a été supprimé, ou vous n’en faites plus partie.',
          ),
        ],
      );
    }
    final myId = ref.watch(myIdProvider);
    final mine = group.owner.id == myId;
    final side = context.pageMargin;
    final soft = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: context.palette.soft);

    final members = Section(
      title: 'Dans le groupe (${group.members.length})',
      child: KatchiCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: RowList(
          children: [
            for (final GroupMember(:device) in group.members)
              KatchiRow(
                leading: DeviceBadge(
                  name: device.name,
                  platform: device.platform,
                  size: 42,
                ),
                title: device.name,
                subtitle: device.id == myId
                    ? 'Cet appareil'
                    : device.id == group.owner.id
                    ? 'A créé le groupe'
                    : device.platform.label,
                trailing: !mine || device.id == myId
                    ? null
                    : IconButton(
                        tooltip: 'Retirer ${device.name}',
                        onPressed: () => _remove(group, device),
                        icon: const Icon(Icons.close_rounded, size: 21),
                      ),
              ),
          ],
        ),
      ),
    );
    final around = switch (ref.watch(discoveryProvider)) {
      DiscoveryResults(:final devices) => [
        for (final device in devices)
          if (!group.contains(device.id)) device,
      ],
      _ => const <Device>[],
    };
    final add = Section(
      title: 'Ajouter un appareil à proximité',
      child: around.isEmpty
          ? Text(
              'Il apparaîtra ici dès qu’il ouvre KATCHI sur Recevoir. Pratique '
              'pour un ordinateur, qui ne peut pas scanner.',
              style: soft,
            )
          : KatchiCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: RowList(
                children: [
                  for (final device in around)
                    KatchiRow(
                      leading: DeviceBadge(
                        name: device.name,
                        platform: device.platform,
                        size: 42,
                      ),
                      title: device.name,
                      subtitle: _inviting == device.id
                          ? 'J’attends sa réponse…'
                          : device.platform.label,
                      trailing: TextButton(
                        onPressed: _inviting == null
                            ? () => _add(device)
                            : null,
                        child: Text(
                          'Ajouter',
                          semanticsLabel: 'Ajouter ${device.name}',
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
    final entry = _Entry(groupId: group.id, name: group.name);
    const gap = SizedBox(height: 20);
    final alone = group.members.length < 2;

    return KatchiPage.fill(
      title: group.name,
      onBack: back,
      action: HeaderButton(
        icon: mine ? Icons.delete_outline_rounded : Icons.logout_rounded,
        tooltip: mine ? 'Supprimer le groupe' : 'Quitter le groupe',
        onPressed: () => _leave(group),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, 4, side, 16),
              child: context.isWide && mine
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: entry),
                        const SizedBox(width: 40),
                        Expanded(child: Column(children: [members, gap, add])),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (mine) ...[entry, gap],
                        members,
                        if (mine) ...[gap, add],
                      ],
                    ),
            ),
          ),
          PageFooter(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: alone ? null : _share,
                icon: const Icon(Icons.send_rounded, size: 20),
                label: Text(
                  alone
                      ? 'Ajoutez d’abord quelqu’un'
                      : 'Partager avec ${group.name}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Code à faire scanner pour entrer dans le groupe.
class _Entry extends ConsumerWidget {
  const _Entry({required this.groupId, required this.name});

  final String groupId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final receive = ref.watch(receiveStateProvider);
    final start = ref.watch(receiveActionsProvider)?.start;
    final canHost = ref.watch(hotspotActionsProvider) != null;
    if (receive is! ReceiveReady) {
      final starting = receive is ReceiveStarting;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TchiGuide(
            pose: starting ? TchiPose.wait : TchiPose.show,
            text: starting
                ? 'Je prépare le code du groupe…'
                : canHost
                ? 'Il faut un Wi-Fi pour réunir le groupe. Je peux en créer '
                      'un, sans Internet.'
                : 'Mettez tous les appareils du groupe sur le même Wi-Fi, même '
                      'sans Internet.',
          ),
          if (!starting) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: start,
              child: Text(canHost ? 'Créer un Wi-Fi' : 'Réessayer'),
            ),
          ],
        ],
      );
    }
    final own = QrPayload.parse(receive.qrData);
    final code = QrPayload(
      addresses: own.addresses,
      port: own.port,
      fingerprint: own.fingerprint,
      wifi: own.wifi,
      secret: ref
          .read(groupsControllerProvider.notifier)
          .openInvitation(groupId)
          .secret,
      group: (groupId, name),
    ).encode();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TchiGuide(
          pose: TchiPose.point,
          text:
              'Faites scanner ce code. Tout le monde peut le faire en même '
              'temps.',
          size: 96,
        ),
        const SizedBox(height: 10),
        Center(
          child: SizedBox.square(
            dimension: 232,
            child: KatchiQrCode(code, label: 'Code du groupe à scanner'),
          ),
        ),
        if (receive.wifi case final wifi?) ...[
          const SizedBox(height: 8),
          Text(
            'Mon Wi-Fi\u00A0: ${wifi.ssid}\nMot de passe\u00A0: '
            '${wifi.passphrase}',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: context.palette.soft),
          ),
        ],
      ],
    );
  }
}
