import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../layout.dart';
import 'focus_ring.dart';

/// Grande action de l'accueil : « Envoyer » en bleu, « Recevoir » en orange.
class ActionCard extends StatelessWidget {
  const ActionCard.send({super.key, required this.onTap})
    : icon = Icons.send_rounded,
      title = 'Envoyer',
      background = KatchiColors.blue,
      foreground = KatchiColors.white;

  const ActionCard.receive({super.key, required this.onTap})
    : icon = Icons.file_download_outlined,
      title = 'Recevoir',
      background = KatchiColors.orange,
      foreground = KatchiColors.night;

  final VoidCallback onTap;
  final IconData icon;
  final String title;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: FocusRing(
          borderRadius: KatchiRadius.large,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: KatchiRadius.large,
              boxShadow: [
                BoxShadow(
                  color: background.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: background,
              borderRadius: KatchiRadius.large,
              child: InkWell(
                onTap: onTap,
                borderRadius: KatchiRadius.large,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: context.isWide ? 34 : 22,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: context.isWide ? 60 : 44,
                        color: foreground,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge?.copyWith(
                          color: foreground,
                        ),
                      ),
                      Text(
                        'des fichiers',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyLarge?.copyWith(color: foreground),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
