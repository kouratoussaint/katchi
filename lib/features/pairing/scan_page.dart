import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_zxing/scanner.dart' as zxing;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../design_system/design_system.dart';
import 'pairing_state.dart';

/// Lecture du QR Code d'association. L'image reste sur l'appareil.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key});

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends ConsumerState<ScanPage> {
  bool _done = false;

  void _onDetect(zxing.BarcodeCapture capture) {
    if (_done || !mounted) return;
    _done = true;
    final text = capture.barcodes.first.text;
    context.go(AppDestination.devices.path);
    ref.read(pairingControllerProvider.notifier).pairWithQr(text);
  }

  @override
  Widget build(BuildContext context) {
    return KatchiPage.fill(
      title: 'Scanner le QR Code',
      onBack: () => context.go(AppDestination.devices.path),
      backOnWide: true,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          context.pageMargin,
          8,
          context.pageMargin,
          20,
        ),
        child: Column(
          children: [
            Text(
              'Sur l’autre appareil, ouvrez Recevoir puis activez la '
              'visibilité.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 14),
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
                    color: KatchiColors.white,
                    child: Center(
                      child: SingleChildScrollView(
                        child: error is zxing.CameraPermissionException
                            ? const EmptyState(
                                icon: Icons.no_photography_outlined,
                                title: 'Caméra non autorisée',
                                message:
                                    'Autorisez la caméra pour KATCHI dans les '
                                    'réglages du téléphone, ou utilisez la '
                                    'saisie d’adresse.',
                              )
                            : const EmptyState(
                                icon: Icons.no_photography_outlined,
                                title: 'Caméra indisponible',
                                message:
                                    'Utilisez la recherche d’appareils ou la '
                                    'saisie d’adresse.',
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
