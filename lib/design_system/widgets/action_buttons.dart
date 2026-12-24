import 'package:material_ui/material_ui.dart';

import '../colors.dart';

/// Bouton teinté des maquettes : « Pause » en bleu, « Annuler » en rouge.
class TintedButton extends StatelessWidget {
  const TintedButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: danger
            ? KatchiColors.dangerTint
            : KatchiColors.blueTint,
        foregroundColor: danger ? KatchiColors.danger : KatchiColors.blue,
        elevation: 0,
      ),
      icon: Icon(icon, size: 22),
      label: Text(label),
    );
  }
}

/// Deux boutons côte à côte, ou empilés si la place manque.
class ButtonPair extends StatelessWidget {
  const ButtonPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.textScalerOf(context).scale(1) >= 1.4;
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [first, const SizedBox(height: 10), second],
      );
    }
    return Row(
      children: [
        Expanded(child: first),
        const SizedBox(width: 12),
        Expanded(child: second),
      ],
    );
  }
}
