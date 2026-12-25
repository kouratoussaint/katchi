import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/transfers/transfers_state.dart';
import 'destinations.dart';
import 'router.dart';

/// Montre une demande dès son arrivée, puis le transfert dès son départ, quel
/// que soit l'écran ouvert : une demande sans réponse expire en deux minutes.
class TransferHost extends ConsumerWidget {
  const TransferHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(incomingRequestsProvider, (before, now) {
      if (now.isNotEmpty && (before?.isEmpty ?? true)) {
        context.go(AppRoutes.incomingRequests);
      }
    });
    ref.listen(activeTransferProvider, (before, now) {
      if (now != null && before == null) {
        context.go(AppDestination.transfers.path);
      }
    });
    return child;
  }
}
