import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/models/share_group.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import 'groups_state.dart';

String deviceCount(int count) =>
    '$count ${count < 2 ? 'appareil' : 'appareils'}';

/// Pastille d'un groupe.
class GroupBadge extends StatelessWidget {
  const GroupBadge({super.key, this.size = 42});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: KatchiColors.blue,
        borderRadius: BorderRadius.circular(size * 0.34),
        border: Border.all(color: KatchiColors.white, width: size * 0.06),
      ),
      child: Icon(
        Icons.groups_rounded,
        size: size * 0.58,
        color: KatchiColors.white,
      ),
    ),
  );
}

/// Groupes à toucher, puis de quoi en créer un.
class GroupStrip extends ConsumerWidget {
  const GroupStrip({
    super.key,
    required this.onGroup,
    this.enabled = true,
    this.onCard = true,
  });

  /// Faux quand les pastilles sont posées sur le fond de l'écran.
  final bool onCard;

  final ValueChanged<ShareGroup> onGroup;

  /// Faux si rien ne peut partir pour l'instant.
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final group in groups) ...[
            _Chip(
              icon: Icons.groups_rounded,
              label: group.name,
              semantics:
                  'Groupe ${group.name}, ${deviceCount(group.members.length)}',
              onTap: enabled ? () => onGroup(group) : null,
              onCard: onCard,
            ),
            const SizedBox(width: 8),
          ],
          _Chip(
            icon: groups.isEmpty ? Icons.groups_rounded : Icons.add_rounded,
            label: groups.isEmpty ? 'Partager avec un groupe' : 'Groupes',
            semantics: groups.isEmpty ? null : 'Mes groupes, en créer un',
            onCard: onCard,
            onTap: () {
              ref.read(playSoundProvider)(KatchiSound.tap);
              context.go(AppRoutes.groups);
            },
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onCard,
    this.semantics,
  });

  final bool onCard;

  final IconData icon;
  final String label;
  final String? semantics;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = onTap == null ? palette.soft : palette.ink;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semantics ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: onCard ? palette.tint : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: KatchiRadius.small,
          side: BorderSide(color: palette.line),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: KatchiRadius.small,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 21, color: color),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: color),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
