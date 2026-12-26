import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../../app/destinations.dart';
import '../../app/navigation.dart';
import '../../app/router.dart';
import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'hotspot_state.dart';
import 'receive_state.dart';

/// Ouvrir cette page suffit pour recevoir : l'appareil écoute et montre son
/// code.
class ReceivePage extends ConsumerStatefulWidget {
  const ReceivePage({super.key});

  @override
  ConsumerState<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends ConsumerState<ReceivePage> {
  bool _visible = false;
  Timer? _renewal;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    // Hors de la construction : ces actions changent l'état affiché.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_visible) {
        final state = ref.read(receiveStateProvider);
        if (state is ReceiveInactive || state is ReceiveNoNetwork) {
          ref.read(receiveActionsProvider)?.start();
        }
      }
      _planRenewal(ref.read(receiveStateProvider));
    });
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual(receiveStateProvider, (_, now) => _planRenewal(now));
  }

  /// Le code ne sert que deux minutes : en montrer un neuf avant la fin.
  void _planRenewal(ReceiveState state) {
    _renewal?.cancel();
    if (!_visible || state is! ReceiveReady) return;
    final left = state.qrExpiresAt.difference(ref.read(clockProvider)());
    final wait = left - const Duration(seconds: 5);
    _renewal = Timer(wait.isNegative ? Duration.zero : wait, () {
      if (mounted) ref.read(receiveActionsProvider)?.renewQr();
    });
  }

  @override
  void dispose() {
    _renewal?.cancel();
    super.dispose();
  }

  (TchiPose, String) _guide(
    ReceiveState state,
    HotspotState hotspot, {
    required bool canHost,
  }) => switch (state) {
    ReceiveInactive() => (
      TchiPose.sleep,
      'Je me repose. Réveillez-moi quand vous attendez des fichiers.',
    ),
    ReceiveStarting() when hotspot is HotspotStarting => (
      TchiPose.wait,
      'Pas de Wi-Fi ici\u00A0? J’en crée un pour vous deux. Si Android pose une '
          'question, acceptez.',
    ),
    ReceiveStarting() => (TchiPose.wait, 'Une seconde, je m’installe…'),
    ReceiveFailed() => (
      TchiPose.sad,
      'Je n’arrive pas à écouter. Vérifiez votre Wi-Fi, puis réessayez.',
    ),
    ReceiveNoNetwork() when hotspot is HotspotFailed => (
      TchiPose.sad,
      hotspot.failure.message,
    ),
    ReceiveNoNetwork() when canHost => (
      TchiPose.show,
      'Pas de Wi-Fi ici. Je peux en créer un pour vous deux, sans Internet et '
          'sans toucher à votre forfait.',
    ),
    ReceiveNoNetwork() => (
      TchiPose.sad,
      'Pas de Wi-Fi ici. Mettez les deux appareils sur le même Wi-Fi, même '
          'sans Internet.',
    ),
    ReceiveReady(wifi: _?) => (
      TchiPose.hear,
      'J’ai créé un Wi-Fi pour vous deux\u00A0! Votre proche scanne ce code. Sur '
          'ordinateur, touchez «\u00A0Besoin d’aide\u00A0?\u00A0».',
    ),
    ReceiveReady(announcement: Announcement.active) => (
      TchiPose.hear,
      'J’écoute… Votre proche vous choisit, ou scanne ce code.',
    ),
    ReceiveReady(announcement: Announcement.pending) => (
      TchiPose.hear,
      'Votre proche peut scanner ce code. Si une question s’affiche, '
          'acceptez-la.',
    ),
    ReceiveReady(announcement: Announcement.denied) => (
      TchiPose.show,
      'Votre proche peut scanner ce code. Pour qu’il vous trouve tout seul, '
          'autorisez KATCHI dans Réglages, Confidentialité, Réseau local.',
    ),
    ReceiveReady() => (
      TchiPose.hear,
      'Votre proche scanne ce code pour vous trouver.',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receiveStateProvider);
    final actions = ref.watch(receiveActionsProvider);
    final textTheme = Theme.of(context).textTheme;
    final hotspot = ref.watch(hotspotStateProvider);
    final canHost = ref.watch(hotspotActionsProvider) != null;
    final (pose, text) = _guide(state, hotspot, canHost: canHost);
    final ready = state is ReceiveReady ? state : null;

    void stop() {
      actions?.stop();
      openSection(context, ref, AppDestination.home);
    }

    final button = switch (state) {
      ReceiveReady() || ReceiveStarting() => FilledButton(
        onPressed: actions == null ? null : stop,
        child: const Text('Arrêter'),
      ),
      ReceiveInactive() => FilledButton(
        onPressed: actions?.start,
        child: const Text('Recevoir'),
      ),
      ReceiveNoNetwork() when canHost && hotspot is! HotspotFailed =>
        FilledButton(
          onPressed: actions?.start,
          child: const Text('Créer un Wi-Fi'),
        ),
      _ => FilledButton(
        onPressed: actions?.start,
        child: const Text('Réessayer'),
      ),
    };

    return KatchiPage.fill(
      title: ready == null ? 'Recevoir' : 'Prêt à recevoir',
      flood: KatchiPalette.receive,
      body: WithFooter(
        footer: ButtonPair(
          first: SoftButton(
            label: 'Besoin d’aide\u00A0?',
            onPressed: () => context.go(AppRoutes.receiveHelp),
          ),
          second: button,
        ),
        children: [
          if (ready != null) ...[
            Text(
              'Vos proches vous voient sous ce nom :',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium,
            ),
            Text(
              ready.deviceName,
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: context.isShort ? 190 : 236,
              ),
              child: Radar(
                inward: true,
                active: ready != null,
                center: ready == null
                    ? const SizedBox.shrink()
                    : _QrCode(ready.qrData),
              ),
            ),
          ),
          const SizedBox(height: 8),
          BottomPanel(
            children: [
              TchiGuide(
                pose: pose,
                text: text,
                size: context.isShort ? 76 : 96,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QrCode extends StatelessWidget {
  const _QrCode(this.data);

  final String data;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260, maxHeight: 260),
      child: AspectRatio(
        aspectRatio: 1,
        child: Semantics(
          label: 'Code à scanner par votre proche',
          image: true,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: KatchiColors.white,
              borderRadius: BorderRadius.all(Radius.circular(26)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: PrettyQrView.data(
                data: data,
                decoration: const PrettyQrDecoration(
                  shape: PrettyQrSmoothSymbol(
                    roundFactor: 0,
                    color: KatchiColors.night,
                  ),
                  quietZone: PrettyQrQuietZone.standard,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
