import 'package:material_ui/material_ui.dart';

import '../layout.dart';
import '../palette.dart';

/// Bloc teinté à coins arrondis.
class KatchiCard extends StatelessWidget {
  const KatchiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.tint,
    borderRadius: KatchiRadius.medium,
    clipBehavior: Clip.antiAlias,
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
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, color: palette.accent),
      title: Text(title, style: textTheme.titleSmall),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: textTheme.bodySmall?.copyWith(color: palette.soft),
            ),
      trailing: Icon(Icons.chevron_right_rounded, color: palette.soft),
      onTap: onTap,
    );
  }
}
