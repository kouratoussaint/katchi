import 'dart:io';
import 'dart:typed_data';

import '../transfer/protocol/manifest.dart';
import 'free_space.dart';

class StorageFull implements Exception {
  const StorageFull();
}

class StorageDenied implements Exception {
  const StorageDenied();
}

/// L'élément reçu a été déplacé ou effacé depuis.
class MissingFile implements Exception {
  const MissingFile();
}

/// Aucune application de l'appareil ne sait ouvrir ce fichier.
class NoViewer implements Exception {
  const NoViewer();
}

/// Endroit où arrivent les fichiers reçus.
///
/// Un « emplacement » désigne un élément principal déjà rangé. Son écriture
/// dépend du système : elle se garde telle quelle et ne se lit qu'ici.
abstract interface class ReceivedFiles {
  /// [expectedBytes] permet de refuser d'avance si la place manque. [places]
  /// vient d'un lot arrêté avant la fin : ses dossiers sont complétés.
  Future<ReceivedBatch> begin(
    int expectedBytes, {
    Map<String, String> places = const {},
  });

  /// Emplacement en clair, par exemple « Téléchargements/KATCHI ».
  String get label;

  /// Montre les fichiers reçus dans l'outil du système.
  Future<void> reveal();
  bool get canReveal;

  Future<bool> exists(String place);

  /// Ouvre un fichier avec l'application prévue, ou montre un dossier.
  Future<void> open(String place);

  /// De quoi l'envoyer à quelqu'un d'autre. Nul si le système ne le permet
  /// pas.
  Future<String?> source(String place);
}

/// Chaque fichier devient visible dès qu'il est complet et vérifié : un arrêt
/// ne fait perdre que celui qui était en route.
abstract interface class ReceivedBatch {
  /// Emplacement de chaque élément principal déjà rangé, selon son nom dans
  /// la liste reçue.
  Map<String, String> get places;

  /// [grouped] : inutile sans le reste de son dossier. Le fichier attend alors
  /// [keepGroup].
  Future<ReceivedOutput> createFile(String path, {bool grouped = false});
  Future<void> createFolder(String path);

  /// Rend visible, d'un seul coup, un dossier complet.
  Future<void> keepGroup(String root);

  /// Efface ce qui n'est pas complet.
  Future<void> close();
}

abstract interface class ReceivedOutput {
  Future<void> write(Uint8List bytes);

  /// Le fichier est complet et vérifié : le ranger, sans rien écraser.
  Future<void> keep();

  /// Abandonne le fichier.
  Future<void> close();
}

/// Dossier ordinaire : ordinateurs, iOS et anciens Android. L'emplacement est
/// le nom dans ce dossier, car le chemin complet peut changer sur iOS.
class DirectoryReceivedFiles implements ReceivedFiles {
  DirectoryReceivedFiles({
    required this.locate,
    required this.label,
    required this.openFolder,
    this.openFile,
  });

  final Future<Directory> Function() locate;
  final Future<void> Function(Directory)? openFolder;
  final Future<void> Function(File)? openFile;

  @override
  final String label;

  static const _prefix = '.katchi-';
  static const _suffix = '.partiel';

  @override
  Future<ReceivedBatch> begin(
    int expectedBytes, {
    Map<String, String> places = const {},
  }) async {
    final root = await locate();
    await root.create(recursive: true);
    await _removeLeftovers(root);
    final free = freeSpace(root.path);
    if (free != null && free < expectedBytes) throw const StorageFull();
    final id = DateTime.now().microsecondsSinceEpoch;
    final temporary = Directory('${root.path}/$_prefix$id$_suffix');
    await temporary.create();
    return _DirectoryBatch(root, temporary, {...places});
  }

  @override
  bool get canReveal => openFolder != null;

  @override
  Future<void> reveal() async {
    final root = await locate();
    await root.create(recursive: true);
    await openFolder?.call(root);
  }

  Future<String> _path(String place) async => '${(await locate()).path}/$place';

  @override
  Future<bool> exists(String place) async => _exists(await _path(place));

  @override
  Future<void> open(String place) async {
    final path = await _path(place);
    switch (await FileSystemEntity.type(path)) {
      case FileSystemEntityType.notFound:
        throw const MissingFile();
      case FileSystemEntityType.directory:
        await (openFolder ?? (throw const NoViewer()))(Directory(path));
      default:
        await (openFile ?? (throw const NoViewer()))(File(path));
    }
  }

  @override
  Future<String?> source(String place) async {
    final path = await _path(place);
    if (!await _exists(path)) throw const MissingFile();
    return path;
  }

  /// Lots abandonnés par un arrêt brutal. Une seule réception à la fois : tout
  /// dossier provisoire présent ici est donc orphelin.
  static Future<void> _removeLeftovers(Directory root) async {
    await for (final item in root.list()) {
      final name = item.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (item is Directory &&
          name.startsWith(_prefix) &&
          name.endsWith(_suffix)) {
        await item.delete(recursive: true);
      }
    }
  }
}

Future<bool> _exists(String path) async =>
    await FileSystemEntity.type(path, followLinks: false) !=
    FileSystemEntityType.notFound;

class _DirectoryBatch implements ReceivedBatch {
  _DirectoryBatch(this._root, this._temporary, this.places);

  final Directory _root;
  final Directory _temporary;

  @override
  final Map<String, String> places;

  static String _first(String path) => path.split('/').first;

  static Future<String> _free(String folder, String name) async {
    var free = name;
    for (var i = 2; await _exists('$folder/$free'); i++) {
      free = numberedName(name, i);
    }
    return free;
  }

  /// Un dossier déjà présent n'est jamais complété, sauf s'il vient du même
  /// envoi : « nom (2) » est créé.
  Future<String> _place(String root) async =>
      places[root] ??= await _free(_root.path, root);

  @override
  Future<ReceivedOutput> createFile(String path, {bool grouped = false}) async {
    final file = File('${_temporary.path}/$path');
    await file.parent.create(recursive: true);
    return _FileOutput(
      await file.open(mode: FileMode.writeOnly),
      grouped ? null : () => _keep(file, path),
    );
  }

  Future<void> _keep(File file, String path) async {
    final slash = path.lastIndexOf('/');
    if (slash < 0) {
      final name = await _free(_root.path, path);
      await file.rename('${_root.path}/$name');
      places[path] = name;
      return;
    }
    final root = _first(path);
    final folder =
        '${_root.path}/${await _place(root)}'
        '${path.substring(root.length, slash)}';
    await Directory(folder).create(recursive: true);
    await file.rename(
      '$folder/${await _free(folder, path.substring(slash + 1))}',
    );
  }

  @override
  Future<void> createFolder(String path) async {
    final root = _first(path);
    final place = await _place(root);
    await Directory('${_root.path}/$place${path.substring(root.length)}')
        .create(recursive: true);
  }

  @override
  Future<void> keepGroup(String root) async {
    final name = await _free(_root.path, root);
    await Directory('${_temporary.path}/$root').rename('${_root.path}/$name');
    places[root] = name;
  }

  @override
  Future<void> close() async {
    try {
      await _temporary.delete(recursive: true);
    } on FileSystemException {
      // Sera effacé au prochain lot.
    }
  }
}

class _FileOutput implements ReceivedOutput {
  _FileOutput(this._file, this._keep);

  final RandomAccessFile _file;
  final Future<void> Function()? _keep;

  @override
  Future<void> write(Uint8List bytes) => _file.writeFrom(bytes);

  @override
  Future<void> keep() async {
    await _file.close();
    await _keep?.call();
  }

  @override
  Future<void> close() => _file.close();
}
