import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../colors.dart';
import '../layout.dart';

/// Ligne commune : pastille d'icône, titre, détail et élément de fin.
class KatchiRow extends StatelessWidget {
  const KatchiRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: KatchiRadius.small,
              ),
              child: Icon(icon, color: color, size: 23),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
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
                      color: KatchiColors.nightMuted,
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
  }
}

(IconData, Color) _fileStyle(FileKind kind) => switch (kind) {
  FileKind.folder => (Icons.folder_rounded, KatchiColors.orange),
  FileKind.image => (Icons.image_rounded, KatchiColors.blue),
  FileKind.video => (Icons.movie_rounded, KatchiColors.blue),
  FileKind.audio => (Icons.music_note_rounded, KatchiColors.night),
  FileKind.archive => (Icons.folder_zip_rounded, KatchiColors.orange),
  FileKind.pdf => (Icons.picture_as_pdf_rounded, KatchiColors.danger),
  FileKind.presentation => (Icons.slideshow_rounded, KatchiColors.orange),
  FileKind.spreadsheet => (Icons.table_chart_rounded, KatchiColors.success),
  FileKind.document => (Icons.description_rounded, KatchiColors.blue),
  FileKind.other => (Icons.insert_drive_file_rounded, KatchiColors.night),
};

class FileRow extends StatelessWidget {
  const FileRow({super.key, required this.item, this.trailing, this.onTap});

  final FileItem item;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _fileStyle(item.kind);
    final size = formatBytes(item.bytes);
    return KatchiRow(
      icon: icon,
      color: color,
      title: item.name,
      subtitle: switch (item.childCount) {
        null => size,
        final count => '$count ${count < 2 ? 'élément' : 'éléments'} • $size',
      },
      trailing: trailing,
      onTap: onTap,
    );
  }
}

IconData deviceIcon(DevicePlatform platform) => switch (platform) {
  DevicePlatform.android => Icons.phone_android_rounded,
  DevicePlatform.ios => Icons.phone_iphone_rounded,
  DevicePlatform.windows => Icons.laptop_windows_rounded,
  DevicePlatform.macos => Icons.laptop_mac_rounded,
};

/// Appareil joignable : le texte « Disponible » double la pastille verte.
class DeviceRow extends StatelessWidget {
  const DeviceRow({
    super.key,
    required this.device,
    this.paired = false,
    this.action,
    this.onTap,
  });

  final Device device;

  /// Identité vérifiée par QR Code ou par comparaison de code.
  final bool paired;

  /// Texte de l'action, lorsque la ligne est sélectionnable.
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return KatchiRow(
      icon: deviceIcon(device.platform),
      color: KatchiColors.blue,
      title: device.name,
      subtitle:
          '${device.platform.label} • Disponible'
          '${paired ? ' • Associé' : ''}',
      trailing: onTap == null
          ? Icon(
              paired ? Icons.verified_user_rounded : Icons.check_circle_rounded,
              color: KatchiColors.success,
              size: 20,
            )
          : action != null
          ? Text(
              action!,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(color: KatchiColors.blue),
            )
          : const Icon(
              Icons.chevron_right_rounded,
              color: KatchiColors.nightMuted,
            ),
      onTap: onTap,
    );
  }
}

/// Lignes séparées par un filet, à placer dans une carte sans marge.
class RowList extends StatelessWidget {
  const RowList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0)
            const Divider(height: 1, indent: 68, color: KatchiColors.border),
          child,
        ],
      ],
    );
  }
}
