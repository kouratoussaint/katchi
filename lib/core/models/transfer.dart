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
    'Votre proche ne vous reconnaît plus. Réessayez : un code à taper '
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

/// Élément d'un partage passé.
class SharedItem {
  const SharedItem({
    required this.name,
    required this.kind,
    required this.bytes,
    this.childCount,
    this.doneAt,
    this.keptFiles,
    this.place,
  });

  final String name;
  final FileKind kind;
  final int bytes;
  final int? childCount;

  /// Heure d'arrivée, mesurée. Nulle si l'élément n'est pas arrivé en entier.
  final DateTime? doneAt;

  /// Dossier arrivé en partie : combien de ses fichiers sont là.
  final int? keptFiles;

  /// Où il est rangé, pour un élément reçu. Voir ReceivedFiles.
  final String? place;

  /// [id] distingue deux éléments du même nom.
  FileItem file(String id) => switch (kind) {
    FileKind.folder => FileItem.folder(
      id: id,
      name: name,
      bytes: bytes,
      childCount: childCount ?? 0,
    ),
    FileKind.app => FileItem.app(id: id, name: name, bytes: bytes),
    _ => FileItem.file(id: id, name: name, bytes: bytes),
  };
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
    this.id,
    this.startedAt,
    this.items = const [],
    this.keptFiles = 0,
  });

  final TransferDirection direction;
  final String peerName;
  final TransferOutcome outcome;
  final int fileCount;
  final int bytes;
  final DateTime finishedAt;
  final Duration? duration;
  final TransferFailure? failure;

  /// Fichiers bien arrivés, même si le partage s'est arrêté avant la fin.
  final int keptFiles;

  /// Vrai si une partie seulement est arrivée.
  bool get isPartial => outcome != TransferOutcome.completed && keptFiles > 0;

  /// Dossier des fichiers reçus, en clair.
  final String? savedIn;

  /// Applications d'Android parmi les éléments, le temps d'afficher le
  /// résultat : l'historique ne garde que des nombres de fichiers.
  final int apps;

  /// Numéro dans la liste, une fois enregistré.
  final int? id;
  final DateTime? startedAt;

  /// Vide dans la liste : le détail n'est lu qu'à l'ouverture d'un partage.
  final List<SharedItem> items;

  TransferRecord withItems(List<SharedItem> items) => TransferRecord(
    id: id,
    direction: direction,
    peerName: peerName,
    outcome: outcome,
    fileCount: fileCount,
    bytes: bytes,
    startedAt: startedAt,
    finishedAt: finishedAt,
    duration: duration,
    failure: failure,
    savedIn: savedIn,
    apps: apps,
    items: items,
    keptFiles: keptFiles,
  );
}

class IncomingRequest {
  const IncomingRequest({
    required this.id,
    required this.sender,
    required this.items,
    this.alreadyHere = 0,
    this.group,
  });

  final String id;
  final Device sender;
  final List<FileItem> items;

  /// Octets déjà arrivés, quand l'expéditeur termine un envoi arrêté.
  final int alreadyHere;

  /// Nom du groupe avec qui l'expéditeur partage, s'il y en a un.
  final String? group;
}
