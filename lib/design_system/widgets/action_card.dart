import 'package:material_ui/material_ui.dart';

import '../katchi_icons.dart';

import '../colors.dart';
import '../layout.dart';
import 'focus_ring.dart';

/// Grande action de l'accueil : « Envoyer » en bleu, « Recevoir » en orange.
class ActionCard extends StatefulWidget {
  const ActionCard.send({super.key, required this.onTap})
    : icon = KatchiIcons.avion,
      title = 'Envoyer',
      lift = const Offset(0.16, -0.07),
      fill = KatchiColors.blueFill,
      glow = KatchiColors.blue;

  const ActionCard.receive({super.key, required this.onTap})
    : icon = KatchiIcons.flecheBac,
      title = 'Recevoir',
      lift = const Offset(0, 0.14),
      fill = KatchiColors.orangeFill,
      glow = KatchiColors.orange;

  final VoidCallback onTap;
  final IconData icon;
  final String title;

  /// Élan de l'icône sous le doigt ou la souris.
  final Offset lift;
  final Gradient fill;
  final Color glow;

  @override
  State<ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<ActionCard> {
  bool _pressed = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final time = still ? Duration.zero : const Duration(milliseconds: 220);
    final wide = context.isWide;
    final moving = _pressed || _hovered;
    // Au moins 18 : en dessous, le blanc sur l'orange ne se lit plus.
    final style = Theme.of(context).textTheme.titleLarge
        ?.copyWith(color: KatchiColors.white, height: 1.3);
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
                    color: widget.glow.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: widget.fill,
                    borderRadius: KatchiRadius.large,
                  ),
                  child: InkWell(
                    onTap: widget.onTap,
                    onHighlightChanged: (on) => setState(() => _pressed = on),
                    onHover: (on) => setState(() => _hovered = on),
                    borderRadius: KatchiRadius.large,
                    child: Padding(
                      padding: wide
                          ? const EdgeInsets.fromLTRB(30, 20, 26, 18)
                          : const EdgeInsets.fromLTRB(16, 14, 12, 14),
                      child: Row(
                        crossAxisAlignment: wide
                            ? CrossAxisAlignment.center
                            : CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSlide(
                                  offset: moving ? widget.lift : Offset.zero,
                                  duration: time,
                                  curve: Curves.easeOutBack,
                                  child: Icon(
                                    widget.icon,
                                    size: wide ? 48 : 38,
                                    color: KatchiColors.white,
                                  ),
                                ),
                                SizedBox(height: wide ? 6 : 8),
                                // Jamais coupé, même en très grands
                                // caractères.
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    // En grands caractères, un mot lisible
                                    // vaut mieux que deux lignes réduites.
                                    MediaQuery.textScalerOf(context).scale(1) >=
                                            1.3
                                        ? widget.title
                                        : '${widget.title}\ndes fichiers',
                                    softWrap: false,
                                    style: style,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedSlide(
                            offset: moving
                                ? const Offset(0.12, 0)
                                : Offset.zero,
                            duration: time,
                            curve: Curves.easeOutBack,
                            child: Container(
                              width: wide ? 44 : 30,
                              height: wide ? 44 : 30,
                              decoration: const BoxDecoration(
                                color: Color(0x38FFFFFF),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                KatchiIcons.chevron,
                                size: wide ? 28 : 21,
                                color: KatchiColors.white,
                              ),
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
      ),
    );
  }
}
