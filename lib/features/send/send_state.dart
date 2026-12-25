import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/device.dart';
import '../../core/models/file_item.dart';
import '../../core/services.dart';
import '../../storage/outgoing_files.dart';
import '../../transfer/protocol/manifest.dart';
import '../pairing/pairing_state.dart';
import '../transfers/transfers_state.dart';

/// Éléments ajoutés et, parmi eux, ceux cochés pour l'envoi.
class SendSelection {
  const SendSelection({
    this.items = const [],
    this.checkedIds = const {},
    this.adding = false,
    this.problem,
  });

  final List<FileItem> items;
  final Set<String> checkedIds;

  /// Vrai pendant la lecture des éléments choisis, longue pour un gros dossier.
  final bool adding;

  /// Dernier ajout impossible, à expliquer à l'écran.
  final String? problem;

  List<FileItem> get checked =>
      items.where((item) => checkedIds.contains(item.id)).toList();
}

/// Actions d'envoi. Une action absente n'est pas proposée à l'écran.
class SendActions {
  const SendActions({
    required this.addFiles,
    required this.toggle,
    required this.remove,
    required this.sendTo,
    this.addFolder,
    this.dropPaths,
  });

  final VoidCallback addFiles;

  /// Nul sur iOS : le sélecteur de dossiers n'y est pas encore livré.
  final VoidCallback? addFolder;

  /// Glisser-déposer, sur ordinateur seulement.
  final ValueChanged<List<String>>? dropPaths;
  final ValueChanged<FileItem> toggle;
  final ValueChanged<FileItem> remove;
  final ValueChanged<Device> sendTo;
}

class SelectionController extends Notifier<SendSelection> {
  final _outgoing = <String, OutgoingItem>{};

  @override
  SendSelection build() => const SendSelection();

  OutgoingFiles get _files => ref.read(outgoingFilesProvider);

  Future<void> addFiles() => _add(_files.pickFiles);

  Future<void> addFolder() => _add(() async => [?await _files.pickFolder()]);

  Future<void> addPaths(List<String> paths) =>
      _add(() => _files.fromPaths(paths));

  Future<void> _add(Future<List<OutgoingItem>> Function() pick) async {
    if (state.adding) return;
    _publish(adding: true);
    try {
      final picked = await pick();
      final count = {
        ..._outgoing,
        for (final p in picked) p.item.id: p,
      }.values.fold(0, (sum, item) => sum + item.files.length);
      if (count > maxManifestEntries) throw const TooManyFiles();
      final checked = {...state.checkedIds};
      for (final outgoing in picked) {
        _outgoing[outgoing.item.id] = outgoing;
        checked.add(outgoing.item.id);
      }
      _publish(checked: checked);
    } on TooManyFiles {
      _publish(
        problem:
            'Trop de fichiers à la fois : $maxManifestEntries au plus. '
            'Envoyez-les en plusieurs fois.',
      );
    } on Object {
      _publish(problem: 'KATCHI n’a pas pu lire cet élément. Réessayez.');
    }
  }

  void toggle(FileItem item) {
    final checked = {...state.checkedIds};
    if (!checked.remove(item.id)) checked.add(item.id);
    _publish(checked: checked);
  }

  void remove(FileItem item) => removeAll({item.id});

  void removeAll(Set<String> ids) {
    _outgoing.removeWhere((id, _) => ids.contains(id));
    _publish(checked: state.checkedIds.difference(ids));
  }

  List<OutgoingItem> get checked => [
    for (final item in state.checked) _outgoing[item.id]!,
  ];

  void _publish({Set<String>? checked, bool adding = false, String? problem}) =>
      state = SendSelection(
        items: [for (final outgoing in _outgoing.values) outgoing.item],
        checkedIds: checked ?? state.checkedIds,
        adding: adding,
        problem: problem,
      );
}

final selectionControllerProvider =
    NotifierProvider<SelectionController, SendSelection>(
      SelectionController.new,
    );

final sendSelectionProvider = Provider<SendSelection>(
  (ref) => ref.watch(selectionControllerProvider),
);

final sendActionsProvider = Provider<SendActions?>((ref) {
  final selection = ref.watch(selectionControllerProvider.notifier);
  final platform = ref.watch(devicePlatformProvider);

  Future<void> deliver(Device device, List<OutgoingItem> items) async {
    if (items.isEmpty || ref.read(transferBusyProvider)) return;
    // Un appareil jamais associé doit d'abord être vérifié.
    if (!ref.read(pairedIdsProvider).contains(device.id)) {
      final pairing = ref.read(pairingControllerProvider.notifier);
      await pairing.pairWithDevice(device);
      if (!ref.read(pairedIdsProvider).contains(device.id)) return;
      await pairing.closed;
    }
    await ref
        .read(transferControllerProvider.notifier)
        .send(
          device,
          items,
          retry: () => deliver(device, items),
          onCompleted: () =>
              selection.removeAll({for (final item in items) item.item.id}),
        );
  }

  return SendActions(
    addFiles: selection.addFiles,
    addFolder: platform == DevicePlatform.ios ? null : selection.addFolder,
    dropPaths: platform.isMobile ? null : selection.addPaths,
    toggle: selection.toggle,
    remove: selection.remove,
    sendTo: (device) => deliver(device, selection.checked),
  );
});
