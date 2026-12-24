import 'package:material_ui/material_ui.dart';

import '../colors.dart';

enum StateTone {
  neutral(KatchiColors.blue, KatchiColors.blueTint),
  success(KatchiColors.success, KatchiColors.successTint),
  danger(KatchiColors.danger, KatchiColors.dangerTint);

  const StateTone(this.color, this.tint);

  final Color color;
  final Color tint;
}

/// État d'un écran : vide, attente, réussite ou erreur, avec action éventuelle.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon,
    this.illustration,
    required this.title,
    required this.message,
    this.tone = StateTone.neutral,
    this.action,
  }) : assert((icon == null) != (illustration == null));

  final IconData? icon;
  final Widget? illustration;
  final String title;
  final String message;
  final StateTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Column(
        children: [
          illustration ??
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: tone.tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: tone.color),
              ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: KatchiColors.nightMuted,
              ),
            ),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}
