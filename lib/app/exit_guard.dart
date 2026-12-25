import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design_system/design_system.dart';
import '../features/transfers/transfers_state.dart';

/// Sur ordinateur, demande confirmation avant de quitter pendant un transfert,
/// puis prévient l'autre appareil.
class ExitGuard extends ConsumerStatefulWidget {
  const ExitGuard({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ExitGuard> createState() => _ExitGuardState();
}

class _ExitGuardState extends ConsumerState<ExitGuard> {
  late final AppLifecycleListener _listener;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onExitRequested: _confirm);
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  Future<AppExitResponse> _confirm() async {
    final transfers = ref.read(transferControllerProvider.notifier);
    if (ref.read(activeTransferProvider) == null) return AppExitResponse.exit;
    if (_asking) return AppExitResponse.cancel;
    _asking = true;
    final confirmed = await confirmAction(
      context,
      title: 'Quitter pendant le transfert ?',
      message: 'Le transfert sera annulé sur les deux appareils.',
      confirmLabel: 'Annuler et quitter',
      cancelLabel: 'Poursuivre',
    );
    _asking = false;
    if (!confirmed) return AppExitResponse.cancel;
    await transfers.cancelAndWait();
    return AppExitResponse.exit;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
