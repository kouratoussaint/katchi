import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/services.dart';
import '../features/send/send_state.dart';
import 'destinations.dart';
import 'navigation.dart';
import 'router.dart';

/// Range dans la sacoche les fichiers confiés par une autre application, puis
/// la montre : la personne voit tout avant d'envoyer.
class ShareHost extends ConsumerStatefulWidget {
  const ShareHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShareHost> createState() => _ShareHostState();
}

class _ShareHostState extends ConsumerState<ShareHost> {
  StreamSubscription<void>? _arrivals;
  Future<void> _last = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final share = ref.read(incomingShareProvider);
      if (share == null) return;
      void look() => _last = _last.then((_) => _collect());
      _arrivals = share.arrived.listen((_) => look());
      look();
    });
  }

  Future<void> _collect() async {
    final List<String> files;
    try {
      files = await ref.read(incomingShareProvider)!.take();
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
    if (files.isEmpty || !mounted) return;
    // Un ajout déjà commencé, par exemple un gros dossier, passe d'abord.
    while (ref.read(sendSelectionProvider).adding) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (!mounted) return;
    }
    final added = await ref
        .read(selectionControllerProvider.notifier)
        .addPaths(files);
    if (!mounted) return;
    announceSection(ref, AppDestination.send);
    // En cas de problème, Envoyer l'explique.
    context.go(added ? AppRoutes.bag : AppDestination.send.path);
  }

  @override
  void dispose() {
    unawaited(_arrivals?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
