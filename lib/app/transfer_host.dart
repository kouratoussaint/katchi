import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/models/transfer.dart';
import '../core/sounds.dart';
import '../design_system/design_system.dart';
import '../features/receive/request_sheet.dart';
import '../features/transfers/transfers_state.dart';
import 'destinations.dart';

/// Montre une demande dès son arrivée, puis le transfert dès son départ, quel
/// que soit l'écran ouvert : une demande sans réponse expire en deux minutes.
class TransferHost extends ConsumerStatefulWidget {
  const TransferHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TransferHost> createState() => _TransferHostState();
}

class _TransferHostState extends ConsumerState<TransferHost> {
  final _sheet = SheetHandle();

  @override
  void initState() {
    super.initState();
    ref.listenManual(incomingRequestsProvider, (before, now) {
      if (now.isNotEmpty && (before?.isEmpty ?? true)) {
        _play(KatchiSound.request);
        unawaited(HapticFeedback.mediumImpact());
      }
      _syncSheet();
    }, fireImmediately: true);
    ref.listenManual(activeTransferProvider, (before, now) {
      if (now != null && before == null) {
        context.go(AppDestination.transfers.path);
      }
      if (now == null || before?.status == now.status) return;
      switch (now.status) {
        case TransferStatus.running
            when before?.status != TransferStatus.paused:
          _play(
            now.direction == TransferDirection.send
                ? KatchiSound.send
                : KatchiSound.receive,
          );
        case TransferStatus.running || TransferStatus.paused:
          _play(KatchiSound.pause);
        case TransferStatus.interrupted:
          _play(KatchiSound.no);
        default:
      }
    });
    ref.listenManual(lastResultProvider, (_, now) {
      if (now == null) return;
      final completed = now.outcome == TransferOutcome.completed;
      _play(completed ? KatchiSound.done : KatchiSound.no);
      if (completed) unawaited(HapticFeedback.heavyImpact());
    });
  }

  void _play(KatchiSound sound) => ref.read(playSoundProvider)(sound);

  void _syncSheet() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    if (ref.read(incomingRequestsProvider).isEmpty) {
      _sheet.close();
    } else {
      _sheet.open(context, (_) => const RequestSheet());
    }
  });

  @override
  Widget build(BuildContext context) => widget.child;
}
