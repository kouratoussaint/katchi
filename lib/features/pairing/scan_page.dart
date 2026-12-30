import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_zxing/scanner.dart' as zxing;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/sounds.dart';
import '../../design_system/design_system.dart';
import '../send/send_state.dart';
import 'pairing_state.dart';

/// Ce que l'on fait du code lu.
enum ScanUse { pair, send, group }

/// Lecture du code affiché par l'autre appareil. L'image reste ici.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key, this.use = ScanUse.pair});

  /// Pour envoyer, la sélection part dès que l'appareil est reconnu.
  final ScanUse use;

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends ConsumerState<ScanPage> {
  bool _done = false;

  void _leave() => context.go(switch (widget.use) {
    ScanUse.pair => AppDestination.devices.path,
    ScanUse.send => AppRoutes.recipient,
    ScanUse.group => AppRoutes.groups,
  });

  void _onDetect(zxing.BarcodeCapture capture) {
    if (_done || !mounted) return;
    _done = true;
    final text = capture.barcodes.first.text;
    ref.read(playSoundProvider)(KatchiSound.found);
    final send = widget.use == ScanUse.send
        ? ref.read(sendActionsProvider)?.scan
        : null;
    _leave();
    if (send != null) {
      send(text);
    } else {
      ref.read(pairingControllerProvider.notifier).pairWithQr(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = context.pageMargin;
    return KatchiPage.fill(
      title: 'Visez le code',
      flood: widget.use == ScanUse.send ? KatchiPalette.send : null,
      onBack: _leave,
      body: Padding(
        padding: EdgeInsets.fromLTRB(side, 4, side, 20),
        child: Column(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: KatchiRadius.large,
                child: zxing.BarcodeScanner(
                  template: const zxing.ScannerTemplate(
                    formats: {zxing.BarcodeFormat.qrCode},
                    closeButton: false,
                    showResult: false,
                  ),
                  texts: zxing.ScannerLocalizationsFr(),
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => ColoredBox(
                    color: context.palette.page,
                    child: Center(
                      child: SingleChildScrollView(
                        child: Moment(
                          pose: TchiPose.sad,
                          title: 'Je ne vois rien',
                          message: error is zxing.CameraPermissionException
                              ? 'Autorisez l’appareil photo pour KATCHI dans '
                                    'les réglages du téléphone.'
                              : 'L’appareil photo n’est pas disponible. '
                                    'Revenez en arrière, puis touchez «\u00A0Besoin '
                                    'd’aide ?\u00A0».',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.use == ScanUse.group
                  ? 'Le créateur du groupe l’ouvre dans Groupes\u00A0: le code '
                        's’affiche sur son écran.'
                  : 'Votre proche touche Recevoir\u00A0: le code s’affiche sur '
                        'son écran.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
