import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import '../../network/pairing/rescue_code.dart';

/// Demande le code de secours affiché par l'autre appareil.
Future<(String, int)?> askForRescueCode(BuildContext context) =>
    showKatchiSheet<(String, int)>(context, builder: (_) => const _Rescue());

class _Rescue extends StatefulWidget {
  const _Rescue();

  @override
  State<_Rescue> createState() => _RescueState();
}

class _RescueState extends State<_Rescue> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final found = readRescueCode(_code.text);
    if (found != null) return Navigator.pop(context, found);
    setState(() => _error = 'Ce code n’est pas bon. Vérifiez chaque lettre.');
  }

  @override
  Widget build(BuildContext context) => SheetContent(
    pose: TchiPose.hear,
    title: 'Son code de secours',
    message:
        'Votre proche touche Recevoir, puis «\u00A0Besoin d’aide\u00A0?\u00A0» pour le '
        'voir.',
    children: [
      TextField(
        controller: _code,
        autofocus: true,
        autocorrect: false,
        enableSuggestions: false,
        textAlign: TextAlign.center,
        textCapitalization: TextCapitalization.characters,
        style: Theme.of(context).textTheme.titleLarge,
        decoration: InputDecoration(
          labelText: 'Code de secours',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 14),
      ButtonPair(
        first: SoftButton(
          label: 'Annuler',
          onPressed: () => Navigator.pop(context),
        ),
        second: FilledButton(
          onPressed: _submit,
          child: const Text('Continuer'),
        ),
      ),
    ],
  );
}
