import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../storage/received_files.dart';
import '../send/send_state.dart';

/// Ce que la personne peut faire d'un fichier reçu. Chaque action rend une
/// phrase à lui dire si elle n'a pas pu aboutir.
class ReceivedFileActions {
  const ReceivedFileActions({required this.open, required this.forward});

  final Future<String?> Function(String place) open;

  /// Met l'élément dans la sacoche, pour quelqu'un d'autre.
  final Future<String?> Function(String place) forward;
}

final receivedFileActionsProvider = Provider<ReceivedFileActions>((ref) {
  Future<String?> attempt(
    Future<String?> Function(ReceivedFiles files) action,
  ) async {
    try {
      return await action(await ref.read(receivedFilesProvider.future));
    } on MissingFile {
      return 'Il n’est plus là\u00A0: il a été déplacé ou effacé.';
    } on NoViewer {
      return 'Aucune application ne sait l’ouvrir sur cet appareil.';
    } on Object {
      return 'Je n’arrive pas à l’ouvrir. Essayez encore.';
    }
  }

  return ReceivedFileActions(
    open: (place) => attempt((files) async {
      await files.open(place);
      return null;
    }),
    forward: (place) => attempt((files) async {
      final source = await files.source(place);
      if (source == null) return 'Je ne peux pas encore renvoyer ce dossier.';
      final added = await ref
          .read(selectionControllerProvider.notifier)
          .addPaths([source]);
      return added ? null : ref.read(sendSelectionProvider).problem;
    }),
  );
});
