import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/name_parts.dart';
import '../core/services.dart';
import '../design_system/design_system.dart';
import '../features/devices/local_device.dart';
import '../features/receive/receive_state.dart';
import '../network/pairing/pairing_models.dart';

/// À la première ouverture, demande le prénom : « Awa » se reconnaît mieux que
/// « Samsung SM-A145F ». Jamais posé si le nom le contient déjà, et une seule
/// fois.
class FirstNameHost extends ConsumerStatefulWidget {
  const FirstNameHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FirstNameHost> createState() => _FirstNameHostState();
}

class _FirstNameHostState extends ConsumerState<FirstNameHost> {
  static const _asked = 'prénom demandé';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  Future<void> _ask() async {
    final store = await ref.read(localStoreProvider.future);
    if (!mounted) return;
    final device = await ref.read(localDeviceProvider.future);
    if (!mounted ||
        store.setting(_asked) != null ||
        ref.read(localDeviceProvider.notifier).isNamed ||
        splitDeviceName(device.name).model != null) {
      return;
    }
    store.saveSetting(_asked, 'oui');
    final name = await showKatchiSheet<String>(
      context,
      builder: (_) => const _FirstNameSheet(),
    );
    if (name == null || !mounted) return;
    await ref
        .read(localDeviceProvider.notifier)
        .rename(nameWithPerson(name, device.name, maxDeviceNameLength));
    if (!mounted) return;
    final receive = ref.read(receiveControllerProvider.notifier);
    if (receive.isRunning) await receive.start();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _FirstNameSheet extends StatefulWidget {
  const _FirstNameSheet();

  @override
  State<_FirstNameSheet> createState() => _FirstNameSheetState();
}

class _FirstNameSheetState extends State<_FirstNameSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => SheetContent(
    pose: TchiPose.wave,
    title: 'Bienvenue\u00A0! Quel est votre prénom\u00A0?',
    message:
        'Vos proches vous reconnaîtront tout de suite quand vous partagez.',
    children: [
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: 20,
        textCapitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.givenName],
        decoration: const InputDecoration(labelText: 'Votre prénom'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 10),
      ButtonPair(
        first: SoftButton(
          label: 'Plus tard',
          onPressed: () => Navigator.pop(context),
        ),
        second: FilledButton(
          onPressed: _name.text.trim().isEmpty ? null : _submit,
          child: const Text('C’est moi'),
        ),
      ),
    ],
  );
}
