import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../palette.dart';

/// Bouton secondaire, dans la teinte de l'écran.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData? icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = FilledButton.styleFrom(
      backgroundColor: palette.tint,
      foregroundColor: palette.ink,
      elevation: 0,
    );
    final text = Text(label, textAlign: TextAlign.center);
    return icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 21),
            label: text,
          );
  }
}

/// Bouton de réception : orange, texte bleu nuit.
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
      backgroundColor: KatchiColors.orange,
      foregroundColor: KatchiColors.night,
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
  const ButtonPair({super.key, required this.first, required this.second});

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
          Expanded(child: first),
          const SizedBox(width: 10),
          Expanded(child: second),
        ],
      ),
    );
  }
}
