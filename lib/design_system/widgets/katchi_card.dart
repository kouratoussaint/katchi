import 'package:material_ui/material_ui.dart';

import '../katchi_icons.dart';

import '../palette.dart';
import 'surface.dart';

/// Bloc blanc à coins arrondis.
class KatchiCard extends StatelessWidget {
  const KatchiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Surface(
    child: Padding(padding: padding, child: child),
  );
}

/// Ligne ouvrant une autre page, à placer dans une [KatchiCard] sans marge.
class KatchiLinkTile extends StatelessWidget {
  const KatchiLinkTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, color: iconColor ?? palette.accent),
      title: Text(title, style: textTheme.titleSmall),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: textTheme.bodySmall?.copyWith(color: palette.soft),
            ),
      trailing: Icon(KatchiIcons.chevron, size: 20, color: palette.ink),
      onTap: onTap,
    );
  }
}
