import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/transfer.dart';
import '../../core/services.dart';

class HistoryController extends Notifier<List<TransferRecord>> {
  @override
  List<TransferRecord> build() =>
      ref.watch(localStoreProvider).value?.history() ?? const [];

  Future<void> add(TransferRecord record) async {
    final store = await ref.read(localStoreProvider.future);
    store.addRecord(record);
    if (ref.mounted) state = store.history();
  }

  Future<void> clear() async {
    (await ref.read(localStoreProvider.future)).clearHistory();
    if (ref.mounted) state = const [];
  }
}

final historyControllerProvider =
    NotifierProvider<HistoryController, List<TransferRecord>>(
      HistoryController.new,
    );

/// Historique local, du plus récent au plus ancien.
final historyProvider = Provider<List<TransferRecord>>(
  (ref) => ref.watch(historyControllerProvider),
);

final clearHistoryProvider = Provider<VoidCallback>(
  (ref) => ref.watch(historyControllerProvider.notifier).clear,
);

/// Un partage de la liste, ses éléments, et combien il y en avait en tout.
final shareProvider = Provider.family<(TransferRecord, int)?, int>((ref, id) {
  final record = ref
      .watch(historyProvider)
      .where((record) => record.id == id)
      .firstOrNull;
  if (record == null) return null;
  final (items, total) =
      ref.watch(localStoreProvider).value?.sharedItems(id) ??
      (record.items, record.items.length);
  return (record.withItems(items), total);
});
