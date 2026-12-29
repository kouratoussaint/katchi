import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../layout.dart';
import 'focus_ring.dart';

/// Grande action de l'accueil : « Envoyer » en bleu, « Recevoir » en orange.
class ActionCard extends StatefulWidget {
  const ActionCard.send({super.key, required this.onTap})
    : icon = Icons.send_rounded,
      title = 'Envoyer',
      lift = const Offset(0.16, -0.07),
      background = KatchiColors.blue,
      foreground = KatchiColors.white;

  const ActionCard.receive({super.key, required this.onTap})
    : icon = Icons.file_download_outlined,
      title = 'Recevoir',
      lift = const Offset(0, 0.14),
      background = KatchiColors.orange,
      foreground = KatchiColors.night;

  final VoidCallback onTap;
  final IconData icon;
  final String title;

  /// Élan de l'icône sous le doigt ou la souris.
  final Offset lift;
  final Color background;
  final Color foreground;

  @override
  State<ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<ActionCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final still = MediaQuery.disableAnimationsOf(context);
    final time = still ? Duration.zero : const Duration(milliseconds: 220);
    final wide = context.isWide;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: AnimatedScale(
          scale: _pressed ? 0.95 : 1,
          duration: time,
          curve: Curves.easeOutBack,
          child: FocusRing(
            borderRadius: KatchiRadius.large,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: KatchiRadius.large,
                boxShadow: [
                  BoxShadow(
                    color: widget.background.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Material(
                color: widget.background,
                borderRadius: KatchiRadius.large,
                child: InkWell(
                  onTap: widget.onTap,
                  onHighlightChanged: (on) => setState(() => _pressed = on),
                  onHover: (on) => setState(() => _hovered = on),
                  borderRadius: KatchiRadius.large,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: wide ? 28 : 20,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSlide(
                          offset: _pressed || _hovered
                              ? widget.lift
                              : Offset.zero,
                          duration: time,
                          curve: Curves.easeOutBack,
                          child: Icon(
                            widget.icon,
                            size: wide ? 54 : 42,
                            color: widget.foreground,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Jamais coupé en deux, même en très grands caractères.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            softWrap: false,
                            style: textTheme.titleLarge?.copyWith(
                              fontSize: 17,
                              color: widget.foreground,
                            ),
                          ),
                        ),
                        Text(
                          'des fichiers',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: widget.foreground,
                          ),
                        ),
                      ],
                    ),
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
