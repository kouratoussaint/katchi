import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/models/share_group.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../pairing/pairing_state.dart';
import 'group_strip.dart';
import 'groups_state.dart';

/// Groupes de cet appareil.
class GroupsPage extends ConsumerWidget {
  const GroupsPage({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    ref.read(playSoundProvider)(KatchiSound.tap);
    final name = await showKatchiSheet<String>(
      context,
      builder: (_) => const _NameSheet(),
    );
    if (name == null) return;
    final group = await ref.read(createGroupProvider)(name);
    if (group == null || !context.mounted) return;
    context.go(AppRoutes.group(group.id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    final myId = ref.watch(myIdProvider);
    final canScan = ref.watch(canScanQrProvider);
    final create = FilledButton(
      onPressed: () => _create(context, ref),
      child: const Text('Créer un groupe', textAlign: TextAlign.center),
    );
    final join = SoftButton(
      icon: Icons.qr_code_scanner_rounded,
      label: 'Rejoindre',
      onPressed: () => context.go(AppRoutes.groupScanner),
    );
    return KatchiPage(
      title: 'Mes groupes',
      onBack: () => context.go(AppDestination.home.path),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: MaxWidth(
            560,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TchiGuide(
                  pose: groups.isEmpty ? TchiPose.show : TchiPose.idle,
                  text: groups.isEmpty
                      ? 'Famille, classe, bureau… Réunissez-les une fois, puis '
                            'partagez à tous d’un coup.'
                      : 'Choisissez un groupe pour partager ou voir qui en '
                            'fait partie.',
                ),
                const SizedBox(height: 12),
                if (groups.isNotEmpty) ...[
                  KatchiCard(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: RowList(
                      children: [
                        for (final group in groups)
                          KatchiRow(
                            leading: const GroupBadge(),
                            title: group.name,
                            subtitle: group.owner.id == myId
                                ? '${deviceCount(group.members.length)}, créé '
                                      'par vous'
                                : '${deviceCount(group.members.length)}, créé '
                                      'par ${group.owner.name}',
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: context.palette.soft,
                            ),
                            onTap: () => context.go(AppRoutes.group(group.id)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                ButtonPair(first: create, second: canScan ? join : null),
                if (!canScan) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Pour entrer dans le groupe de quelqu’un, laissez KATCHI '
                    'ouvert sur Recevoir\u00A0: il vous ajoutera depuis son '
                    'appareil.',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: context.palette.soft),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

typedef CreateGroup = Future<ShareGroup?> Function(String name);

final createGroupProvider = Provider<CreateGroup>(
  (ref) => ref.watch(groupsControllerProvider.notifier).create,
);

class _NameSheet extends StatefulWidget {
  const _NameSheet();

  @override
  State<_NameSheet> createState() => _NameSheetState();
}

class _NameSheetState extends State<_NameSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => SheetContent(
    pose: TchiPose.think,
    title: 'Comment s’appelle ce groupe\u00A0?',
    message: 'Tous ses membres verront ce nom.',
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: ShareGroup.maxNameLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Par exemple, Famille'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 10),
      ButtonPair(
        first: SoftButton(
          label: 'Annuler',
          onPressed: () => Navigator.pop(context),
        ),
        second: FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _submit,
          child: const Text('Créer'),
        ),
      ),
    ],
  );
}
