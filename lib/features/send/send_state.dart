import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';

/// Éléments ajoutés et, parmi eux, ceux cochés pour l'envoi.
class SendSelection {
  const SendSelection({this.items = const [], this.checkedIds = const {}});

  final List<FileItem> items;
  final Set<String> checkedIds;

  List<FileItem> get checked =>
      items.where((item) => checkedIds.contains(item.id)).toList();
}

/// Actions d'envoi. Une action absente désactive la commande à l'écran.
class SendActions {
  const SendActions({
    required this.addFiles,
    required this.addFolder,
    required this.toggle,
    required this.remove,
    required this.sendTo,
  });

  final VoidCallback addFiles;
  final VoidCallback addFolder;
  final ValueChanged<FileItem> toggle;
  final ValueChanged<FileItem> remove;
  final ValueChanged<Device> sendTo;
}

final sendSelectionProvider = Provider<SendSelection>(
  (ref) => const SendSelection(),
);

/// Nul tant que la sélection réelle n'est pas livrée (Lot 04).
final sendActionsProvider = Provider<SendActions?>((ref) => null);
