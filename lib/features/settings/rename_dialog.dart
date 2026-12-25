import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import '../../network/pairing/pairing_models.dart';

Future<String?> askForName(BuildContext context, String current) =>
    showKatchiSheet<String>(context, builder: (_) => _Rename(current: current));

class _Rename extends StatefulWidget {
  const _Rename({required this.current});

  final String current;

  @override
  State<_Rename> createState() => _RenameState();
}

class _RenameState extends State<_Rename> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = cleanDeviceName(_name.text);
    if (name != null) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => SheetContent(
    pose: TchiPose.idle,
    title: 'Mon nom pour les autres',
    message: 'Vos proches le voient quand vous partagez avec eux.',
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: maxDeviceNameLength,
        decoration: const InputDecoration(labelText: 'Nom de cet appareil'),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 10),
      ButtonPair(
        first: SoftButton(
          label: 'Annuler',
          onPressed: () => Navigator.pop(context),
        ),
        second: FilledButton(
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ),
    ],
  );
}
