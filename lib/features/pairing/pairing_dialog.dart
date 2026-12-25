import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';
import 'pairing_state.dart';

/// Ouvre la fenêtre d'association dès qu'il s'en présente une, quel que soit
/// l'écran affiché et l'appareil qui l'a demandée.
class PairingHost extends ConsumerStatefulWidget {
  const PairingHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PairingHost> createState() => _PairingHostState();
}

class _PairingHostState extends ConsumerState<PairingHost> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(pairingStateProvider, (_, state) {
      if (state is! PairingIdle) _show();
    });
    if (ref.read(pairingStateProvider) is! PairingIdle) _show();
  }

  void _show() {
    if (_open) return;
    _open = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const _PairingDialog(),
        );
      }
      _open = false;
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PairingDialog extends ConsumerWidget {
  const _PairingDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pairingStateProvider);
    final controller = ref.read(pairingControllerProvider.notifier);
    ref.listen(pairingStateProvider, (_, next) {
      if (next is PairingIdle) Navigator.of(context).pop();
    });
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.close();
      },
      child: Dialog(
        backgroundColor: KatchiColors.white,
        shape: const RoundedRectangleBorder(borderRadius: KatchiRadius.large),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: Semantics(
              liveRegion: true,
              child: switch (state) {
                PairingIdle() => const SizedBox(height: 120),
                PairingConnecting() => EmptyState(
                  illustration: const SizedBox.square(
                    dimension: 44,
                    child: CircularProgressIndicator(
                      semanticsLabel: 'Connexion en cours',
                    ),
                  ),
                  title: 'Connexion…',
                  message: 'KATCHI vérifie l’identité de l’autre appareil.',
                  action: OutlinedButton(
                    onPressed: controller.close,
                    child: const Text('Annuler'),
                  ),
                ),
                PairingComparing() => _Comparison(
                  state: state,
                  onDecide: controller.decide,
                  onCancel: controller.close,
                ),
                PairingSucceeded(:final peer, trusted: true) => EmptyState(
                  icon: Icons.verified_user_rounded,
                  tone: StateTone.success,
                  title: 'Appareils associés',
                  message: '${peer.name} est un appareil de confiance.',
                  action: FilledButton(
                    onPressed: controller.close,
                    child: const Text('Terminer'),
                  ),
                ),
                PairingSucceeded(:final peer) => EmptyState(
                  icon: Icons.verified_user_rounded,
                  tone: StateTone.success,
                  title: 'Appareils associés',
                  message:
                      'Faire confiance à ${peer.name} évite de refaire cette '
                      'association. Faites ce choix sur les deux appareils. '
                      'Votre accord restera demandé à chaque envoi.',
                  action: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: controller.trust,
                        child: const Text('Faire confiance'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: controller.close,
                        child: const Text('Cette fois seulement'),
                      ),
                    ],
                  ),
                ),
                PairingNeedsWifi(:final access, :final qrData) => EmptyState(
                  icon: Icons.wifi_find_rounded,
                  title: 'Rejoignez d’abord ce Wi-Fi',
                  message:
                      'Dans les réglages Wi-Fi de cet appareil, choisissez '
                      '«\u00A0${access.ssid}\u00A0», mot de passe '
                      '${access.passphrase}. Revenez ensuite ici.',
                  action: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: () => controller.pairWithQr(qrData),
                        child: const Text('C’est fait, continuer'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: controller.close,
                        child: const Text('Annuler'),
                      ),
                    ],
                  ),
                ),
                PairingFailed(:final failure) => EmptyState(
                  icon: Icons.gpp_maybe_outlined,
                  tone: StateTone.danger,
                  title: 'Association impossible',
                  message: failure.message,
                  action: FilledButton(
                    onPressed: controller.close,
                    child: const Text('Fermer'),
                  ),
                ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison({
    required this.state,
    required this.onDecide,
    required this.onCancel,
  });

  final PairingComparing state;
  final void Function({required bool identical}) onDecide;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final code = state.code;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Comparez les deux écrans',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            '${state.peer.name} doit afficher exactement le même code.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
            decoration: const BoxDecoration(
              color: KatchiColors.blueTint,
              borderRadius: KatchiRadius.medium,
            ),
            child: Semantics(
              label: 'Code ${code.split('').join(' ')}',
              excludeSemantics: true,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${code.substring(0, 3)} ${code.substring(3)}',
                  style: textTheme.headlineMedium?.copyWith(
                    fontSize: 40,
                    letterSpacing: 3,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (state.confirmed) ...[
            Text(
              'En attente de la confirmation sur ${state.peer.name}…',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onCancel, child: const Text('Fermer')),
          ] else ...[
            FilledButton(
              onPressed: () => onDecide(identical: true),
              child: const Text('Les codes sont identiques'),
            ),
            const SizedBox(height: 10),
            TintedButton(
              icon: Icons.close_rounded,
              label: 'Codes différents',
              danger: true,
              onPressed: () => onDecide(identical: false),
            ),
          ],
        ],
      ),
    );
  }
}
