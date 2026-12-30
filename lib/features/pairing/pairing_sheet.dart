import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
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
      if (now is PairingCode && before is! PairingCode) {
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
      if (now case PairingSucceeded(trusted: true, group: null)) {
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
      PairingCode(:final code?, :final peer, :final retry) => _ShowCode(
        code: code,
        peer: peer,
        retry: retry,
      ),
      final PairingCode state => _EnterCode(state),
      PairingSucceeded(:final group?) => SheetContent(
        pose: TchiPose.cheer,
        title: 'Vous êtes dans ${group.name}\u00A0!',
        message:
            'Vous recevrez ses partages, et vous pouvez partager avec tout le '
            'groupe.',
        children: [
          FilledButton(
            onPressed: _controller.close,
            child: const Text('D’accord'),
          ),
        ],
      ),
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
}

/// Ici, l'appareil qui demande la connexion.
class _ShowCode extends ConsumerWidget {
  const _ShowCode({
    required this.code,
    required this.peer,
    required this.retry,
  });

  final String code;
  final Device peer;
  final bool retry;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SheetContent(
    pose: retry ? TchiPose.sad : TchiPose.point,
    title: 'Donnez ce code à ${peer.name}',
    message: retry
        ? 'Le code tapé n’était pas le bon. En voici un nouveau.'
        : 'Votre proche doit le taper sur son ${_screen(peer)}.',
    children: [
      _Digits(code),
      const SizedBox(height: 10),
      _Remember(peer),
      const SizedBox(height: 10),
      SoftButton(
        label: 'Annuler',
        onPressed: ref.read(pairingControllerProvider.notifier).close,
      ),
    ],
  );
}

String _screen(Device peer) =>
    peer.platform.isMobile ? 'téléphone' : 'ordinateur';

/// Ici, l'appareil qui reçoit la demande : le code se lit sur l'autre.
class _EnterCode extends ConsumerStatefulWidget {
  const _EnterCode(this.state);

  final PairingCode state;

  @override
  ConsumerState<_EnterCode> createState() => _EnterCodeState();
}

class _EnterCodeState extends ConsumerState<_EnterCode> {
  final _code = TextEditingController();
  final _focus = FocusNode();

  PairingController get _controller =>
      ref.read(pairingControllerProvider.notifier);

  @override
  void didUpdateWidget(_EnterCode old) {
    super.didUpdateWidget(old);
    if (widget.state.retry && !old.state.retry ||
        old.state.checking && !widget.state.checking) {
      _code.clear();
      if (widget.state.retry) unawaited(HapticFeedback.heavyImpact());
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    if (_code.text.length == 6) _controller.enterCode(_code.text);
  }

  @override
  Widget build(BuildContext context) {
    final PairingCode(:peer, :retry, :checking) = widget.state;
    final wrong = retry && !checking && _code.text.isEmpty;
    return SheetContent(
      pose: checking
          ? TchiPose.wait
          : retry
          ? TchiPose.sad
          : TchiPose.hear,
      title: '${peer.name} veut se relier à vous',
      message: checking
          ? 'Je vérifie…'
          : retry
          ? 'Un nouveau code s’affiche sur son ${_screen(peer)}. Tapez-le.'
          : 'Tapez le code affiché sur son ${_screen(peer)}.',
      children: [
        TextField(
          controller: _code,
          focusNode: _focus,
          autofocus: true,
          enabled: !checking,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontSize: 28, letterSpacing: 10),
          decoration: InputDecoration(
            labelText: 'Code à 6 chiffres',
            // Le rouge s'efface dès que la personne tape le nouveau code.
            error: wrong ? const SizedBox.shrink() : null,
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
        if (wrong)
          Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 20,
                color: context.palette.danger,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Ce n’est pas le bon code',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: context.palette.danger),
                  ),
                ),
              ),
            ],
          ),
        const SizedBox(height: 10),
        _Remember(peer),
        const SizedBox(height: 10),
        ButtonPair(
          first: SoftButton(label: 'Refuser', onPressed: _controller.close),
          second: FilledButton(
            onPressed: checking || _code.text.length != 6 ? null : _submit,
            child: const Text('Valider'),
          ),
        ),
      ],
    );
  }
}

/// Retenir l'appareil évite de refaire un code au prochain partage.
class _Remember extends ConsumerStatefulWidget {
  const _Remember(this.peer);

  final Device peer;

  @override
  ConsumerState<_Remember> createState() => _RememberState();
}

class _RememberState extends ConsumerState<_Remember> {
  bool _value = true;

  @override
  void initState() {
    super.initState();
    _tell();
  }

  void _tell() =>
      ref.read(pairingControllerProvider.notifier).remember(value: _value);

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    value: _value,
    onChanged: (value) {
      setState(() => _value = value!);
      _tell();
    },
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: Text(
      'Le reconnaître tout seul la prochaine fois',
      style: Theme.of(context).textTheme.titleSmall,
    ),
  );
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
