import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import 'pairing_state.dart';

/// Ouvre la feuille d'association dès qu'il s'en présente une, quel que soit
/// l'écran affiché et l'appareil qui l'a demandée.
class PairingHost extends ConsumerStatefulWidget {
  const PairingHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PairingHost> createState() => _PairingHostState();
}

class _PairingHostState extends ConsumerState<PairingHost> {
  final _sheet = SheetHandle();

  @override
  void initState() {
    super.initState();
    ref.listenManual(pairingStateProvider, (before, now) {
      final play = ref.read(playSoundProvider);
      if (now is PairingComparing && before is! PairingComparing) {
        play(KatchiSound.request);
      }
      if (now is PairingFailed) play(KatchiSound.no);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(pairingStateProvider) is PairingIdle) {
          _sheet.close();
        } else {
          _sheet.open(context, (_) => const PairingSheet());
        }
      });
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class PairingSheet extends ConsumerStatefulWidget {
  const PairingSheet({super.key});

  @override
  ConsumerState<PairingSheet> createState() => _PairingSheetState();
}

class _PairingSheetState extends ConsumerState<PairingSheet> {
  /// Dernier état à montrer, gardé pendant que la feuille descend.
  PairingState _shown = const PairingConnecting();
  Timer? _leaving;

  PairingController get _controller =>
      ref.read(pairingControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    ref.listenManual(pairingStateProvider, (_, now) {
      if (now is PairingIdle) return;
      setState(() => _shown = now);
      _leaving?.cancel();
      // Déjà retenu : il n'y a rien à demander.
      if (now case PairingSucceeded(trusted: true)) {
        _leaving = Timer(const Duration(milliseconds: 1100), () {
          if (mounted) _controller.close();
        });
      }
    });
    final now = ref.read(pairingStateProvider);
    if (now is! PairingIdle) _shown = now;
  }

  @override
  void dispose() {
    _leaving?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _controller.close();
    },
    child: switch (_shown) {
      PairingIdle() || PairingConnecting() => SheetContent(
        pose: TchiPose.wait,
        title: 'J’y vais…',
        message: 'Je rejoins l’appareil de votre proche.',
        children: [SoftButton(label: 'Annuler', onPressed: _controller.close)],
      ),
      final PairingComparing state => _comparison(state),
      PairingSucceeded(:final peer, trusted: true) => SheetContent(
        pose: TchiPose.yes,
        title: 'C’est bien ${peer.name}\u00A0!',
      ),
      PairingSucceeded(:final peer) => SheetContent(
        pose: TchiPose.yes,
        title: 'Retenir ${peer.name}\u00A0?',
        message:
            'La prochaine fois, je le reconnaîtrai tout seul. Votre accord '
            'restera demandé à chaque envoi.',
        children: [
          FilledButton(
            onPressed: _controller.trust,
            child: const Text('Oui, le retenir'),
          ),
          const SizedBox(height: 10),
          SoftButton(
            label: 'Cette fois seulement',
            onPressed: _controller.close,
          ),
        ],
      ),
      PairingNeedsWifi(:final access, :final qrData) => SheetContent(
        pose: TchiPose.show,
        title: 'Rejoignez d’abord ce Wi-Fi',
        message: 'Ouvrez les réglages Wi-Fi, puis revenez ici.',
        children: [
          WifiCard(name: access.ssid, password: access.passphrase),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => _controller.pairWithQr(qrData),
            child: const Text('C’est fait'),
          ),
          const SizedBox(height: 10),
          SoftButton(label: 'Annuler', onPressed: _controller.close),
        ],
      ),
      PairingFailed(:final failure) => SheetContent(
        pose: TchiPose.sad,
        title: 'Ça n’a pas marché',
        message: failure.message,
        children: [
          FilledButton(
            onPressed: _controller.close,
            child: const Text('D’accord'),
          ),
        ],
      ),
    },
  );

  Widget _comparison(PairingComparing state) {
    final peer = state.peer;
    final where = peer.platform.isMobile ? 'téléphone' : 'ordinateur';
    void yes({required bool remember}) =>
        _controller.decide(identical: true, remember: remember);
    if (state.confirmed) {
      return SheetContent(
        pose: TchiPose.wait,
        title: 'J’attends ${peer.name}',
        message: 'Votre proche doit aussi répondre oui sur son écran.',
        children: [
          _Digits(state.code),
          const SizedBox(height: 16),
          SoftButton(label: 'Annuler', onPressed: _controller.close),
        ],
      );
    }
    return SheetContent(
      pose: TchiPose.think,
      title: 'Première fois avec ${peer.name}',
      message: 'Le même code s’affiche sur son $where\u00A0?',
      children: [
        _Digits(state.code),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => yes(remember: true),
          child: Text(
            'Oui, et retenir ${peer.name}',
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 10),
        ButtonPair(
          first: SoftButton(
            label: 'Oui, cette fois',
            onPressed: () => yes(remember: false),
          ),
          second: SoftButton(
            label: 'Non',
            onPressed: () => _controller.decide(identical: false),
          ),
        ),
      ],
    );
  }
}

class _Digits extends StatelessWidget {
  const _Digits(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Code ${code.split('').join(' ')}',
    excludeSemantics: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final (i, digit) in code.split('').indexed)
            Container(
              width: 44,
              height: 54,
              margin: EdgeInsets.only(left: i == 0 ? 0 : (i == 3 ? 16 : 6)),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.palette.tint,
                borderRadius: KatchiRadius.small,
              ),
              child: Text(
                digit,
                textScaler: TextScaler.noScaling,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontSize: 26),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Nom et mot de passe d'un Wi-Fi à rejoindre.
class WifiCard extends StatelessWidget {
  const WifiCard({super.key, required this.name, required this.password});

  final String name;
  final String password;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget line(String label, String value) => MergeSemantics(
      child: Column(
        children: [
          Text(
            label,
            style: textTheme.bodySmall?.copyWith(color: context.palette.soft),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              heightFactor: 1,
              child: SelectableText(
                value,
                textAlign: TextAlign.center,
                style: textTheme.titleMedium?.copyWith(height: 30 / 15),
              ),
            ),
          ),
        ],
      ),
    );
    return KatchiCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            line('Nom du Wi-Fi', name),
            line('Mot de passe', password),
          ],
        ),
      ),
    );
  }
}
