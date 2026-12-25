import 'package:material_ui/material_ui.dart';

import '../palette.dart';
import 'fill_or_scroll.dart';
import 'tchi.dart';

/// Moment d'un écran, raconté par Tchi : attente, réussite ou difficulté, avec
/// l'action qui permet d'avancer.
class Moment extends StatelessWidget {
  const Moment({
    super.key,
    required this.pose,
    required this.title,
    required this.message,
    this.action,
    this.size = 136,
  });

  final TchiPose pose;
  final String title;
  final String message;
  final Widget? action;
  final double size;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: MaxWidth(
        420,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tchi(pose: pose, size: size),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: context.palette.soft,
                ),
              ),
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}
