import 'package:material_ui/material_ui.dart';

import '../../network/local_network.dart';
import '../../network/pairing/pairing_models.dart';

/// Demande l'adresse et le port affichés sur l'autre appareil.
Future<(String, int)?> askForAddress(BuildContext context) =>
    showDialog<(String, int)>(
      context: context,
      builder: (_) => const _AddressDialog(),
    );

class _AddressDialog extends StatefulWidget {
  const _AddressDialog();

  @override
  State<_AddressDialog> createState() => _AddressDialogState();
}

class _AddressDialogState extends State<_AddressDialog> {
  final _form = GlobalKey<FormState>();
  final _address = TextEditingController();
  final _port = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _port.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, (_address.text.trim(), int.parse(_port.text)));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Saisir une adresse'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Recopiez les valeurs affichées sur l’autre appareil, dans '
              'Recevoir.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _address,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Adresse',
                hintText: '192.168.1.20',
                border: OutlineInputBorder(),
              ),
              validator: (text) => isLocalAddress((text ?? '').trim())
                  ? null
                  : 'Adresse de réseau local attendue',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Port',
                border: OutlineInputBorder(),
              ),
              validator: (text) => isValidPort(int.tryParse(text ?? '') ?? 0)
                  ? null
                  : 'Port entre 1 et 65535',
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Continuer')),
      ],
    );
  }
}
