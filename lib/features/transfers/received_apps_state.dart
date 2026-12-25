import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../storage/app_library.dart';
import 'transfers_state.dart';

/// Applications reçues, relues après chaque partage et chaque installation.
final receivedAppsProvider = FutureProvider.autoDispose<List<ReceivedApp>>((
  ref,
) async {
  ref.watch(lastResultProvider);
  return await ref.watch(appLibraryProvider)?.received() ?? const [];
});

/// Installation en cours et dernier problème rencontré.
class InstallState {
  const InstallState({this.busy, this.problem, this.needsPermission});

  /// Identifiant de l'application que l'on installe.
  final String? busy;
  final String? problem;

  /// Application en attente du réglage d'Android.
  final ReceivedApp? needsPermission;
}

class InstallController extends Notifier<InstallState> {
  @override
  InstallState build() => const InstallState();

  AppLibrary get _library => ref.read(appLibraryProvider)!;

  Future<void> install(ReceivedApp app) async {
    if (state.busy != null) return;
    if (!await _library.canInstall()) {
      if (ref.mounted) state = InstallState(needsPermission: app);
      return;
    }
    await _install(app);
  }

  /// Ouvre le réglage d'Android, puis continue si l'accord est donné.
  Future<void> allow() async {
    final app = state.needsPermission;
    if (app == null) return;
    if (await _library.askInstall() && ref.mounted) await _install(app);
  }

  Future<void> _install(ReceivedApp app) async {
    state = InstallState(busy: app.id);
    final outcome = await _library.install(app);
    if (!ref.mounted) return;
    state = InstallState(problem: outcome.problem);
    ref.invalidate(receivedAppsProvider);
  }

  /// Certains téléphones n'annoncent pas qu'une question a été refusée : au
  /// retour dans KATCHI, le bouton redevient utilisable.
  void resumed() {
    ref.invalidate(receivedAppsProvider);
    final waiting = state.busy;
    if (waiting == null) return;
    unawaited(
      Future<void>.delayed(const Duration(seconds: 4), () {
        if (ref.mounted && state.busy == waiting) {
          state = const InstallState();
          ref.invalidate(receivedAppsProvider);
        }
      }),
    );
  }
}

final installProvider = NotifierProvider<InstallController, InstallState>(
  InstallController.new,
);
