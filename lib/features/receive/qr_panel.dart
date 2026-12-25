import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

import '../../core/services.dart';
import '../../design_system/design_system.dart';
import 'receive_state.dart';

/// QR Code d'association, sa durée de validité et l'adresse de secours.
class QrPanel extends ConsumerStatefulWidget {
  const QrPanel({super.key, required this.ready, required this.onRenew});

  final ReceiveReady ready;
  final VoidCallback? onRenew;

  @override
  ConsumerState<QrPanel> createState() => _QrPanelState();
}

class _QrPanelState extends ConsumerState<QrPanel> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final ready = widget.ready;
    final left = ready.qrExpiresAt.difference(ref.watch(clockProvider)());
    final expired = left <= Duration.zero;
    final seconds = left.inSeconds;
    return KatchiCard(
      child: Column(
        children: [
          Semantics(
            header: true,
            child: Text('Associer un téléphone', style: textTheme.titleMedium),
          ),
          const SizedBox(height: 4),
          Text(
            ready.wifi == null
                ? 'Sur le téléphone : Appareils, puis Scanner un QR Code.'
                : 'Sur le téléphone : Appareils, puis Scanner un QR Code. Il '
                      'rejoindra le réseau ${ready.wifi!.ssid}.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: KatchiColors.nightMuted,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox.square(
            dimension: 232,
            child: expired
                ? const Center(
                    child: Icon(
                      Icons.timer_off_outlined,
                      size: 56,
                      color: KatchiColors.nightMuted,
                    ),
                  )
                : Semantics(
                    label: 'QR Code d’association',
                    image: true,
                    child: ColoredBox(
                      color: KatchiColors.white,
                      child: PrettyQrView.data(
                        data: ready.qrData,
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
          const SizedBox(height: 8),
          Text(
            expired
                ? 'QR Code expiré'
                : 'Valable encore ${seconds ~/ 60}:'
                      '${(seconds % 60).toString().padLeft(2, '0')}',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: widget.onRenew,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('Nouveau QR Code'),
          ),
          const Divider(height: 28, color: KatchiColors.border),
          Text(
            'Sans caméra, saisissez sur l’autre appareil :',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          SelectableText(
            'Adresse ${ready.addresses.join(' ou ')}\nPort ${ready.port}',
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(height: 1.8),
          ),
        ],
      ),
    );
  }
}
