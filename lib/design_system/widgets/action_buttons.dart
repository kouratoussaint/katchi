import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../palette.dart';

/// Bouton secondaire, dans la teinte de l'écran.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    this.icon,
    this.iconColor,
    required this.label,
    required this.onPressed,
  });

  final IconData? icon;
  final Color? iconColor;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style =
        FilledButton.styleFrom(
          backgroundColor: palette.card,
          foregroundColor: palette.ink,
          disabledBackgroundColor: palette.card,
          elevation: 0,
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? BorderSide(color: palette.ink, width: 2.5)
                : BorderSide(color: palette.line),
          ),
        );
    final text = Text(label, textAlign: TextAlign.center);
    return icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 21, color: iconColor),
            label: text,
          );
  }
}

/// Bouton de réception : orange, texte blanc.
class ReceiveButton extends StatelessWidget {
  const ReceiveButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.semanticLabel,
  });

  final String label;

  /// Plus précis pour un lecteur d'écran, dans une liste.
  final String? semanticLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: KatchiColors.orangeDeep,
      foregroundColor: KatchiColors.white,
      // Gras : le blanc sur l'orange en a besoin.
      textStyle: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
    child: Text(
      label,
      textAlign: TextAlign.center,
      semanticsLabel: semanticLabel,
    ),
  );
}

/// Deux boutons côte à côte, ou empilés si la place manque.
class ButtonPair extends StatelessWidget {
  const ButtonPair({
    super.key,
    required this.first,
    required this.second,
    this.secondWider = false,
  });

  /// Quand le second bouton dit plus que le premier.
  final bool secondWider;

  final Widget first;
  final Widget? second;

  @override
  Widget build(BuildContext context) {
    final second = this.second;
    if (second == null) return first;
    final narrow = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 10), second],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(flex: 3, child: first),
          const SizedBox(width: 10),
          Expanded(flex: secondWider ? 5 : 3, child: second),
        ],
      ),
    );
  }
}
