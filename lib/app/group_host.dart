import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/sounds.dart';
import '../design_system/design_system.dart';
import '../features/groups/group_share_state.dart';
import '../features/groups/group_strip.dart';
import '../features/groups/groups_state.dart';
import 'destinations.dart';

/// Montre une invitation dans un groupe, et le partage de groupe dès son
/// départ, quel que soit l'écran ouvert.
class GroupHost extends ConsumerStatefulWidget {
  const GroupHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GroupHost> createState() => _GroupHostState();
}

class _GroupHostState extends ConsumerState<GroupHost> {
  final _sheet = SheetHandle();

  void _play(KatchiSound sound) => ref.read(playSoundProvider)(sound);

  @override
  void initState() {
    super.initState();
    ref.listenManual(groupInviteProvider, (before, now) {
      if (now != null && before == null) _play(KatchiSound.request);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(groupInviteProvider) == null) {
          _sheet.close();
        } else {
          _sheet.open(context, (_) => const _InviteSheet());
        }
      });
    }, fireImmediately: true);
    ref.listenManual(groupShareProvider, (before, now) {
      if (now == null) return;
      if (before == null) {
        _play(KatchiSound.send);
        context.go(AppDestination.transfers.path);
        return;
      }
      if (now.isComplete && !before.isComplete) {
        _play(KatchiSound.done);
      } else if (now.count(MemberStage.done) > before.count(MemberStage.done)) {
        _play(KatchiSound.found);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet();

  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  /// Reste à l'écran pendant que la feuille descend.
  GroupInvite? _shown;

  @override
  Widget build(BuildContext context) {
    final invite = _shown = ref.watch(groupInviteProvider) ?? _shown;
    if (invite == null) return const SizedBox.shrink();
    void answer(bool accepted) =>
        ref.read(groupInviteProvider.notifier).answer(accepted: accepted);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) answer(false);
      },
      child: SheetContent(
        pose: TchiPose.offer,
        title: '${invite.from.name} vous invite dans ${invite.name}',
        message:
            'Un groupe de ${deviceCount(invite.members)}. Vous recevrez ses '
            'partages, toujours avec votre accord.',
        children: [
          ButtonPair(
            first: SoftButton(label: 'Refuser', onPressed: () => answer(false)),
            second: FilledButton(
              onPressed: () => answer(true),
              child: const Text('Rejoindre'),
            ),
          ),
        ],
      ),
    );
  }
}
