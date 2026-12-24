import 'package:material_ui/material_ui.dart';

import '../colors.dart';

/// État vide réel : rien n'est affiché à la place des données absentes.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.icon,
    this.illustration,
    required this.title,
    required this.message,
  }) : assert((icon == null) != (illustration == null));

  final IconData? icon;
  final Widget? illustration;
  final String title;
  final String message;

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
                decoration: const BoxDecoration(
                  color: KatchiColors.blueTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: KatchiColors.blue),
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
        ],
      ),
    );
  }
}
