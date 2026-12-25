import 'device.dart';
import 'file_item.dart';

enum TransferDirection { send, receive }

enum TransferStatus {
  waitingForApproval,
  running,
  paused,

  /// Connexion perdue : KATCHI attend qu'elle revienne pour continuer.
  interrupted,
  verifying,
}

/// Transfert en cours. Chaque valeur doit provenir du moteur de transfert.
class ActiveTransfer {
  const ActiveTransfer({
    required this.direction,
    required this.peer,
    required this.status,
    required this.items,
    required this.transferredBytes,
    required this.totalBytes,
    this.bytesPerSecond,
    this.remaining,
    this.currentItem,
    this.currentItemBytes = 0,
  });

  final TransferDirection direction;
  final Device peer;
  final TransferStatus status;
  final List<FileItem> items;
  final int transferredBytes;
  final int totalBytes;

  /// Nuls tant qu'aucune mesure fiable n'existe.
  final double? bytesPerSecond;
  final Duration? remaining;

  final FileItem? currentItem;
  final int currentItemBytes;

  double get progress => _ratio(transferredBytes, totalBytes);

  double get currentItemProgress =>
      _ratio(currentItemBytes, currentItem?.bytes ?? 0);
}

double _ratio(int done, int total) =>
    total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);

enum TransferOutcome { completed, cancelled, refused, failed }

enum TransferFailure {
  connectionLost(
    'Les deux appareils se sont perdus de vue. Rapprochez-les, sur le même '
    'Wi-Fi, puis réessayez.',
  ),
  notEnoughSpace(
    'Il n’y a plus assez de place sur l’appareil qui reçoit. Libérez-en un '
    'peu, puis réessayez.',
  ),
  integrity(
    'Un fichier est arrivé abîmé, je ne l’ai pas gardé. Relancez l’envoi.',
  ),
  accessDenied('Je n’ai pas pu lire ou ranger un fichier. Essayez encore.'),
  sourceChanged(
    'Un fichier a changé pendant l’envoi. Choisissez-le de nouveau.',
  ),
  notPaired(
    'Votre proche ne vous reconnaît plus. Réessayez : un code à comparer '
    's’affichera.',
  ),
  busy('Votre proche a déjà un partage en cours. Essayez dans un instant.'),
  unreachable(
    'Je ne trouve plus votre proche. Il doit être sur le même Wi-Fi, avec '
    'KATCHI ouvert sur Recevoir.',
  ),
  expired('L’arrêt a duré trop longtemps. Recommencez l’envoi.'),
  invalidRequest('Un fichier porte un nom que l’autre appareil refuse.'),
  unknown('Quelque chose a coincé. Essayez encore.');

  const TransferFailure(this.message);

  final String message;
}

/// Transfert achevé, réussi ou non.
class TransferRecord {
  const TransferRecord({
    required this.direction,
    required this.peerName,
    required this.outcome,
    required this.fileCount,
    required this.bytes,
    required this.finishedAt,
    this.duration,
    this.failure,
    this.savedIn,
    this.apps = 0,
  });

  final TransferDirection direction;
  final String peerName;
  final TransferOutcome outcome;
  final int fileCount;
  final int bytes;
  final DateTime finishedAt;
  final Duration? duration;
  final TransferFailure? failure;

  /// Dossier des fichiers reçus, en clair.
  final String? savedIn;

  /// Applications d'Android parmi les éléments, le temps d'afficher le
  /// résultat : l'historique ne garde que des nombres de fichiers.
  final int apps;
}

class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.sender,
    required this.items,
  });

  final String id;
  final Device sender;
  final List<FileItem> items;
}
