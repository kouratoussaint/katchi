import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../core/menu_bar.dart';
import '../core/models/transfer.dart';
import '../core/preferences.dart';
import '../core/services.dart';
import '../features/pairing/pairing_state.dart';
import '../features/receive/receive_state.dart';
import '../features/send/send_state.dart';
import '../features/transfers/transfers_state.dart';
import 'destinations.dart';
import 'navigation.dart';

/// Tient la barre du haut du Mac à jour et exécute ses raccourcis.
class MenuBarHost extends ConsumerStatefulWidget {
  const MenuBarHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MenuBarHost> createState() => _MenuBarHostState();
}

class _MenuBarHostState extends ConsumerState<MenuBarHost> {
  StreamSubscription<MenuBarAction>? _actions;
  (bool, bool, String?)? _sent;

  @override
  void initState() {
    super.initState();
    final bar = ref.read(menuBarProvider);
    if (bar == null) return;
    _actions = bar.actions.listen(_run);
    void update(Object? _, Object? _) => _update(bar);
    ref
      ..listenManual(preferencesProvider, update)
      ..listenManual(receiveStateProvider, update)
      ..listenManual<ActiveTransfer?>(activeTransferProvider, update)
      // Une demande attend une réponse : la fenêtre doit se rouvrir.
      ..listenManual(incomingRequestsProvider, (_, now) {
        if (now.isNotEmpty) unawaited(bar.showIfHidden());
      })
      ..listenManual(pairingStateProvider, (before, now) {
        if (now is PairingCode && before is! PairingCode) {
          unawaited(bar.showIfHidden());
        }
      });
    // Le réglage enregistré est lu d'abord : pas d'icône fugitive pour qui
    // n'en veut pas.
    unawaited(
      ref.read(localStoreProvider.future).then((_) {
        if (mounted) _update(bar);
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_actions?.cancel());
    super.dispose();
  }

  void _update(MenuBar bar) {
    if (!ref.read(localStoreProvider).hasValue) return;
    final active = ref.read(activeTransferProvider);
    final next = (
      ref.read(preferencesProvider).menuBar,
      ref.read(receiveStateProvider) is ReceiveReady,
      active == null ? null : _describe(active),
    );
    // Une fois par centième, pas à chaque mesure.
    if (next == _sent) return;
    _sent = next;
    final (enabled, receiving, transfer) = next;
    unawaited(
      bar.update(enabled: enabled, receiving: receiving, transfer: transfer),
    );
  }

  static String _describe(ActiveTransfer transfer) {
    final name = transfer.peer.name;
    final percent = formatPercent(transfer.progress);
    return switch (transfer.status) {
      TransferStatus.waitingForApproval => 'J’attends la réponse de $name',
      TransferStatus.paused => 'En pause avec $name, $percent',
      TransferStatus.interrupted => 'Je ne vois plus $name, $percent',
      _ when transfer.direction == TransferDirection.send =>
        'Envoi à $name, $percent',
      _ => 'Réception de $name, $percent',
    };
  }

  Future<void> _run(MenuBarAction action) async {
    if (!mounted) return;
    void open(AppDestination section) => openSection(context, ref, section);
    switch (action) {
      case MenuBarAction.send:
        ref.read(sendTabProvider.notifier).show(SendTab.all);
        open(AppDestination.send);
        // Directement au choix des fichiers.
        ref.read(sendActionsProvider)?.add(SendTab.all);
      case MenuBarAction.receive:
        open(AppDestination.receive);
        if (ref.read(receiveStateProvider) is! ReceiveReady) {
          ref.read(receiveActionsProvider)?.start();
        }
      case MenuBarAction.stopReceiving:
        ref.read(receiveActionsProvider)?.stop();
      case MenuBarAction.transfers:
        open(AppDestination.transfers);
      case MenuBarAction.folder:
        await ref.read(transferControllerProvider.notifier).openReceivedFiles();
      case MenuBarAction.settings:
        open(AppDestination.settings);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
