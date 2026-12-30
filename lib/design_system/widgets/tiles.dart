import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../palette.dart';
import 'katchi_icon.dart';

/// Ligne commune : pastille, titre, détail et élément de fin.
class KatchiRow extends StatelessWidget {
  const KatchiRow({
    super.key,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(vertical: 6),
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final row = Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    subtitle,
                    style: textTheme.bodySmall?.copyWith(
                      color: context.palette.soft,
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    // Sa propre matière : l'effet du doigt se voit aussi sur une carte.
    return Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

KatchiIcon fileIcon(FileKind kind) => switch (kind) {
  FileKind.folder || FileKind.archive => KatchiIcon.dossierRange,
  FileKind.pdf => KatchiIcon.pdf,
  FileKind.presentation => KatchiIcon.presentation,
  FileKind.spreadsheet => KatchiIcon.tableau,
  FileKind.image => KatchiIcon.photo,
  FileKind.video => KatchiIcon.video,
  FileKind.audio => KatchiIcon.musique,
  FileKind.app => KatchiIcon.application,
  _ => KatchiIcon.document,
};

String fileDetail(FileItem item) {
  final size = formatBytes(item.bytes);
  return switch (item.childCount) {
    null => size,
    final count => '$count ${count < 2 ? 'élément' : 'éléments'}, $size',
  };
}

KatchiIcon deviceIcon(DevicePlatform platform) =>
    platform.isMobile ? KatchiIcon.telephone : KatchiIcon.ordinateur;

/// Pastille d'un appareil : téléphone vert, ordinateur bleu.
class DeviceBadge extends StatelessWidget {
  const DeviceBadge({super.key, required this.platform, this.size = 58});

  final DevicePlatform platform;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: platform.isMobile ? palette.goodTint : palette.tint,
        // Se détache d'un fond de couleur, disparaît sur une carte.
        border: Border.all(color: palette.card, width: 2),
        borderRadius: BorderRadius.circular(size * 0.31),
      ),
      child: DrawnIcon(deviceIcon(platform), size: size * 0.56),
    );
  }
}

/// Lignes séparées par un filet.
class RowList extends StatelessWidget {
  const RowList({super.key, required this.children, this.dividers = true});

  final List<Widget> children;
  final bool dividers;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (index, child) in children.indexed) ...[
        if (index > 0 && dividers)
          Divider(height: 1, color: context.palette.line),
        child,
      ],
    ],
  );
}
