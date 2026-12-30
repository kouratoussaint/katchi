import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/preferences.dart';
import '../core/services.dart';
import '../core/sounds.dart';
import '../design_system/design_system.dart';
import '../features/groups/group_share_state.dart';
import '../features/receive/receive_state.dart';
import '../features/transfers/transfers_state.dart';
import 'back_history.dart';
import 'destinations.dart';
import 'exit_guard.dart';

/// Demande à Android de toujours confier le bouton retour à KATCHI. Sinon,
/// les versions récentes ferment l'application sans la prévenir dès qu'un
/// écran intérieur n'a plus rien à refermer.
bool keepBackButton([NavigationNotification? _]) {
  if (defaultTargetPlatform == TargetPlatform.android) {
    unawaited(SystemNavigator.setFrameworkHandlesBack(true));
  }
  return true;
}

/// Bouton ou geste retour du téléphone : ferme la sous-page, puis revient à la
/// section précédente. Sur l'accueil, deux appuis rapprochés quittent KATCHI.
class BackButtonHandler extends ConsumerStatefulWidget {
  const BackButtonHandler({
    super.key,
    required this.shell,
    required this.child,
  });

  final StatefulNavigationShell shell;
  final Widget child;

  @override
  ConsumerState<BackButtonHandler> createState() => _BackButtonHandlerState();
}

class _BackButtonHandlerState extends ConsumerState<BackButtonHandler> {
  late final AppLifecycleListener _listener;

  /// Vrai tant que le message de l'accueil est affiché.
  bool _armed = false;
  bool _goingBack = false;

  /// Vrai quand un partage qui démarre va ouvrir « Transferts ».
  bool _started = false;

  AppDestination get _current =>
      AppDestination.values[widget.shell.currentIndex];

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: keepBackButton);
    WidgetsBinding.instance.addPostFrameCallback((_) => keepBackButton());
    // Une fois le partage lancé, choisir encore le destinataire n'a plus de
    // sens : le retour mène à l'accueil.
    ref.listenManual(activeTransferProvider, (before, now) {
      if (before == null && now != null) {
        _started = _current != AppDestination.transfers;
      }
    });
    ref.listenManual(groupShareProvider, (before, now) {
      if (before == null && now != null) {
        _started = _current != AppDestination.transfers;
      }
    });
  }

  @override
  void didUpdateWidget(BackButtonHandler old) {
    super.didUpdateWidget(old);
    final from = AppDestination.values[old.shell.currentIndex];
    final to = _current;
    if (from == to) return;
    final byButton = _goingBack;
    final started = _started && to == AppDestination.transfers;
    _goingBack = _started = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      final history = ref.read(backHistoryProvider.notifier);
      if (started) {
        history.clear();
      } else if (!byButton) {
        history.moved(from, to);
      }
    });
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  void _back() {
    if (_current == AppDestination.home) return _leave();
    final last = ref.read(lastResultProvider);
    final showsResult =
        _current == AppDestination.transfers &&
        ref.read(activeTransferProvider) == null &&
        last != null &&
        !identical(last, ref.read(seenResultProvider));
    final share = ref.read(groupShareProvider);
    if (share != null && share.isOver) {
      unawaited(ref.read(groupShareActionsProvider).close());
    }
    final history = ref.read(backHistoryProvider.notifier);
    if (showsResult) history.clear();
    ref.read(seenResultProvider.notifier).dismiss();
    ref.read(playSoundProvider)(KatchiSound.tap);
    _goingBack = true;
    widget.shell.goBranch(history.back().index);
  }

  void _leave() {
    final messenger = ScaffoldMessenger.of(context);
    if (_armed) {
      messenger.removeCurrentSnackBar();
      unawaited(_exit());
      return;
    }
    _armed = true;
    final message = showNotice(
      context,
      'Appuyez encore sur Retour pour quitter',
      duration: const Duration(seconds: 2),
    );
    unawaited(message.closed.then((_) => _armed = false));
  }

  Future<void> _exit() async {
    // KATCHI reste à l'écoute derrière sa notification : rien ne s'arrête.
    final standBy = ref.read(standByProvider);
    final listening =
        ref.read(groupShareProvider) != null ||
        ref.read(preferencesProvider).background &&
            ref.read(receiveControllerProvider.notifier).isRunning;
    if (standBy != null && listening && await standBy.leave()) return;
    if (!mounted) return;
    if (await confirmExit(context, ref)) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _back();
    },
    child: widget.child,
  );
}
