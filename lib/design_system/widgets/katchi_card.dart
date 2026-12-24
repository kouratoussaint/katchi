import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../layout.dart';

/// Carte blanche à coins arrondis et ombre discrète.
class KatchiCard extends StatelessWidget {
  const KatchiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: KatchiRadius.medium,
        boxShadow: [
          BoxShadow(
            color: Color(0x0F071B49),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: KatchiColors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: KatchiRadius.medium,
          side: BorderSide(color: KatchiColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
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
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(icon, color: KatchiColors.blue),
      title: Text(title, style: textTheme.titleSmall),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: textTheme.bodySmall?.copyWith(
                color: KatchiColors.nightMuted,
              ),
            ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: KatchiColors.nightMuted,
      ),
      onTap: onTap,
    );
  }
}
