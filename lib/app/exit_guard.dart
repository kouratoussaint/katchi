import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design_system/design_system.dart';
import '../features/groups/group_share_state.dart';
import '../features/transfers/transfers_state.dart';

/// Vrai si rien n'empêche de quitter, ou si la personne accepte d'arrêter le
/// partage en cours. L'autre appareil est alors prévenu.
Future<bool> confirmExit(BuildContext context, WidgetRef ref) async {
  final group = ref.read(groupShareProvider);
  if (ref.read(activeTransferProvider) == null && (group?.isOver ?? true)) {
    await ref.read(groupShareControllerProvider.notifier).close();
    return true;
  }
  final groupShare = ref.read(groupShareControllerProvider.notifier);
  final transfers = ref.read(transferControllerProvider.notifier);
  final confirmed = await confirmAction(
    context,
    title: 'Quitter pendant le partage\u00A0?',
    message: group == null
        ? 'Il s’arrêtera sur les deux appareils.'
        : 'Ceux de ${group.group.name} qui n’ont pas tout reçu devront '
              'attendre un nouvel envoi.',
    confirmLabel: 'Arrêter et quitter',
    cancelLabel: 'Continuer',
  );
  if (confirmed) {
    await Future.wait([transfers.cancelAndWait(), groupShare.close()]);
  }
  return confirmed;
}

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
    if (_asking) return AppExitResponse.cancel;
    _asking = true;
    final confirmed = await confirmExit(context, ref);
    _asking = false;
    return confirmed ? AppExitResponse.exit : AppExitResponse.cancel;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
