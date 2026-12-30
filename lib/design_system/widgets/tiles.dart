import 'package:material_ui/material_ui.dart';

import '../../core/name_parts.dart';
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
  FileKind.folder || FileKind.archive => KatchiIcon.dossier,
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

/// Pastille d'un appareil : l'initiale de sa personne, et son type.
class DeviceBadge extends StatelessWidget {
  const DeviceBadge({
    super.key,
    required this.name,
    required this.platform,
    this.size = 58,
  });

  final String name;
  final DevicePlatform platform;
  final double size;

  static const _colors = [
    Color(0xFF0F7A4D),
    Color(0xFF6A3FD0),
    Color(0xFFC2306B),
    Color(0xFF0B6E8F),
    Color(0xFFA84A00),
    Color(0xFF3B4C9B),
  ];

  @override
  Widget build(BuildContext context) {
    final color = _colors[name.codeUnits.fold(0, (a, b) => a + b) % 6];
    return ExcludeSemantics(
      child: SizedBox(
        width: size + 8,
        height: size + 6,
        child: Stack(
          children: [
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(size * 0.34),
                border: Border.all(color: Colors.white, width: size * 0.06),
              ),
              child: Text(
                splitDeviceName(name).title.characters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w600,
                  fontSize: size * 0.4,
                  color: Colors.white,
                ),
              ),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: size * 0.46,
                height: size * 0.46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(size * 0.15),
                ),
                child: Image.asset(
                  'assets/icones/${deviceIcon(platform).name}_clair.webp',
                  width: size * 0.36,
                  excludeFromSemantics: true,
                ),
              ),
            ),
          ],
        ),
      ),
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
