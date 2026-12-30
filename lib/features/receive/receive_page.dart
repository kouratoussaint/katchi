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
import '../../network/katchi_wifi.dart';
import '../devices/nearby_wifi.dart';
import '../devices/nearby_wifi_card.dart';
import 'hotspot_button.dart';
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
    required bool joinable,
  }) => switch (state) {
    ReceiveInactive() => (
      TchiPose.sleep,
      'Je me repose',
      'Réveillez-moi quand vous attendez des fichiers.',
    ),
    ReceiveStarting() when hotspot is HotspotStarting => (
      TchiPose.wait,
      'Je prépare le Wi-Fi…',
      'Il n’y en a pas ici, j’en crée un pour vous deux. Si Android vous '
          'demande d’allumer le Wi-Fi, faites-le.',
    ),
    ReceiveFailed() => (
      TchiPose.sad,
      'Je n’arrive pas à écouter',
      'Vérifiez votre Wi-Fi, puis réessayez.',
    ),
    ReceiveNoNetwork() when joinable => (
      TchiPose.show,
      'Un Wi-Fi vous attend',
      'Un téléphone l’a créé pour partager. Rejoignez-le d’un clic.',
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
    final joinable = ref.watch(nearbyWifiProvider).found;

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
      action: canHost
          ? HelpButton(onPressed: () => context.go(AppRoutes.receiveHelp))
          : null,
      body: WithFooter(
        footer: ButtonPair(
          // Le Wi-Fi déjà créé s'éteint avec « Arrêter ».
          first: !canHost
              ? SoftButton(
                  label: 'Besoin d’aide\u00A0?',
                  onPressed: () => context.go(AppRoutes.receiveHelp),
                )
              : state is ReceiveReady && state.wifi == null
              ? const HotspotButton()
              : button,
          second: canHost && !(state is ReceiveReady && state.wifi == null)
              ? null
              : button,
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
                      joinable: joinable,
                    );
                    return Moment(
                      pose: pose,
                      size: context.isShort ? 128 : 168,
                      title: title,
                      message: message,
                      action: const NearbyWifiCard(),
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

  KatchiWifi? get katchi => switch (ready.wifi) {
    final access? => KatchiWifi.parse(access.ssid),
    null => null,
  };

  (TchiPose, String) get _guide => switch (ready) {
    ReceiveReady(wifi: _?) => (
      TchiPose.hear,
      katchi == null
          ? 'Un téléphone scanne ce code. Un ordinateur choisit ce Wi-Fi dans '
                'sa liste.'
          : 'Un téléphone scanne ce code. Un ordinateur touche «\u00A0Se '
                'connecter\u00A0» dans KATCHI.',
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
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    final hosting = ready.wifi != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.pageMargin),
          child: Column(
            children: [
              if (!hosting || !large)
                Text(
                  hosting
                      ? 'Mon Wi-Fi :'
                      : 'Vos proches vous voient sous ce nom :',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
              Text(
                katchi?.title ?? ready.wifi?.ssid ?? ready.deviceName,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
              if (ready.wifi case final wifi?)
                Text(
                  'Mot de passe\u00A0: ${wifi.passphrase}',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium,
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: large && hosting
                  ? 150
                  : large || context.isShort
                  ? 180
                  : 236,
            ),
            child: Radar(inward: true, center: KatchiQrCode(ready.qrData)),
          ),
        ),
        const SizedBox(height: 8),
        BottomPanel(
          children: [
            const NearbyWifiCard(
              padding: EdgeInsets.only(bottom: 8),
              quiet: true,
            ),
            TchiGuide(pose: pose, text: text, size: context.isShort ? 76 : 96),
          ],
        ),
      ],
    );
  }
}

/// Code à scanner, toujours sur fond blanc.
class KatchiQrCode extends StatelessWidget {
  const KatchiQrCode(
    this.data, {
    super.key,
    this.label = 'Code à scanner par votre proche',
  });

  final String data;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260, maxHeight: 260),
      child: AspectRatio(
        aspectRatio: 1,
        child: Semantics(
          label: label,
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
