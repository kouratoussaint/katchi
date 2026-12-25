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
    'La connexion entre les deux appareils a été interrompue. Vérifiez '
    'qu’ils sont sur le même réseau, puis réessayez.',
  ),
  notEnoughSpace(
    'L’appareil destinataire n’a pas assez d’espace libre. Libérez de la '
    'place, puis réessayez.',
  ),
  integrity(
    'Le fichier reçu ne correspond pas à l’original et n’a pas été conservé. '
    'Relancez le transfert.',
  ),
  accessDenied(
    'KATCHI n’a pas pu lire ou enregistrer un fichier. Vérifiez les '
    'autorisations, puis réessayez.',
  ),
  sourceChanged(
    'Un fichier a changé ou est devenu illisible pendant l’envoi. '
    'Sélectionnez-le de nouveau.',
  ),
  notPaired(
    'L’autre appareil ne reconnaît plus celui-ci, par exemple après une '
    'fermeture de KATCHI. Réessayez pour les associer de nouveau.',
  ),
  busy('L’autre appareil est déjà occupé par un transfert. Réessayez bientôt.'),
  unreachable(
    'Appareil injoignable. Vérifiez que la réception y est active et que les '
    'deux appareils sont sur le même réseau.',
  ),
  expired(
    'Le transfert est resté arrêté trop longtemps, ou l’autre appareil a été '
    'fermé. Recommencez l’envoi.',
  ),
  invalidRequest(
    'La liste des fichiers contient un nom qui ne peut pas être reçu.',
  ),
  unknown('Le transfert n’a pas pu aboutir. Réessayez.');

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
