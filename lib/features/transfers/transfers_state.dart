import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/transfer.dart';

/// Une action nulle n'est pas proposée à l'écran.
class TransferActions {
  const TransferActions({
    required this.cancel,
    this.pause,
    this.resume,
    this.retry,
    this.openReceivedFiles,
  });

  final VoidCallback cancel;
  final VoidCallback? pause;
  final VoidCallback? resume;
  final VoidCallback? retry;
  final VoidCallback? openReceivedFiles;
}

final activeTransferProvider = Provider<ActiveTransfer?>((ref) => null);

/// Dernier transfert achevé depuis l'ouverture de l'application.
final lastResultProvider = Provider<TransferRecord?>((ref) => null);

/// Historique local, du plus récent au plus ancien.
final historyProvider = Provider<List<TransferRecord>>((ref) => const []);

/// Nul tant que le transfert n'est pas livré (Lot 04).
final transferActionsProvider = Provider<TransferActions?>((ref) => null);

final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
