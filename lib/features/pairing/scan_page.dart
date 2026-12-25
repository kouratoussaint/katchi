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

/// Lecture du code affiché par l'autre appareil. L'image reste ici.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key, this.toSend = false});

  /// Envoie la sélection dès que l'appareil est reconnu.
  final bool toSend;

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends ConsumerState<ScanPage> {
  bool _done = false;

  void _leave() => context.go(
    widget.toSend ? AppRoutes.recipient : AppDestination.devices.path,
  );

  void _onDetect(zxing.BarcodeCapture capture) {
    if (_done || !mounted) return;
    _done = true;
    final text = capture.barcodes.first.text;
    ref.read(playSoundProvider)(KatchiSound.found);
    final send = widget.toSend ? ref.read(sendActionsProvider)?.scan : null;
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
      flood: widget.toSend ? KatchiPalette.send : null,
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
              'Votre proche touche Recevoir : le code s’affiche sur son écran.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
