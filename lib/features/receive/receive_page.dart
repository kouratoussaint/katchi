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

  /// Rien à scanner pour l'instant : Tchi dit où il en est.
  (TchiPose, String, String) _moment(
    ReceiveState state,
    HotspotState hotspot, {
    required bool canHost,
  }) => switch (state) {
    ReceiveInactive() => (
      TchiPose.sleep,
      'Je me repose',
      'Réveillez-moi quand vous attendez des fichiers.',
    ),
    ReceiveStarting() when hotspot is HotspotStarting => (
      TchiPose.wait,
      'Je prépare le Wi-Fi…',
      'Il n’y en a pas ici, j’en crée un pour vous deux. Si Android pose une '
          'question, acceptez.',
    ),
    ReceiveFailed() => (
      TchiPose.sad,
      'Je n’arrive pas à écouter',
      'Vérifiez votre Wi-Fi, puis réessayez.',
    ),
    ReceiveNoNetwork() => (
      canHost && hotspot is! HotspotFailed ? TchiPose.show : TchiPose.sad,
      'Pas de Wi-Fi ici',
      hotspot is HotspotFailed
          ? hotspot.failure.message
          : canHost
          ? 'Je peux en créer un pour vous deux, sans Internet et sans toucher '
                'à votre forfait.'
          : 'Mettez les deux appareils sur le même Wi-Fi, même sans Internet.',
    ),
    ReceiveStarting() ||
    ReceiveReady() => (TchiPose.wait, 'Une seconde…', 'Je m’installe.'),
  };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(receiveStateProvider);
    final actions = ref.watch(receiveActionsProvider);
    final hotspot = ref.watch(hotspotStateProvider);
    final canHost = ref.watch(hotspotActionsProvider) != null;

    void stop() {
      actions?.stop();
      openSection(context, ref, AppDestination.home);
    }

    final button = switch (state) {
      // Discret : ici, on attend.
      ReceiveReady() || ReceiveStarting() => SoftButton(
        label: 'Arrêter',
        onPressed: actions == null ? null : stop,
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
      title: state is ReceiveReady ? 'Prêt à recevoir' : 'Recevoir',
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
          Expanded(
            child: switch (state) {
              final ReceiveReady ready => _Ready(ready),
              _ => Padding(
                padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
                child: Builder(
                  builder: (context) {
                    final (pose, title, message) = _moment(
                      state,
                      hotspot,
                      canHost: canHost,
                    );
                    return Moment(
                      pose: pose,
                      size: context.isShort ? 128 : 168,
                      title: title,
                      message: message,
                    );
                  },
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// Le code à scanner, sous le nom que les autres voient. À part de la page,
/// pour prendre les couleurs du fond orange et non celles de l'écran sombre.
class _Ready extends StatelessWidget {
  const _Ready(this.ready);

  final ReceiveReady ready;

  (TchiPose, String) get _guide => switch (ready) {
    ReceiveReady(wifi: _?) => (
      TchiPose.hear,
      'Wi-Fi créé\u00A0! Votre proche scanne ce code. Avec un ordinateur\u00A0: '
          '«\u00A0Besoin d’aide\u00A0?\u00A0».',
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
    final textTheme = Theme.of(context).textTheme;
    final (pose, text) = _guide;
    // Le code cède de la place avant que la consigne ne passe sous les boutons.
    final tight =
        context.isShort || MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
          child: Column(
            children: [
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
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: tight ? 180 : 236),
            child: Radar(inward: true, center: _QrCode(ready.qrData)),
          ),
        ),
        const SizedBox(height: 8),
        BottomPanel(
          children: [
            TchiGuide(pose: pose, text: text, size: context.isShort ? 76 : 96),
          ],
        ),
      ],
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
