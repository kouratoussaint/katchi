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

/// Endroit où arrivent les fichiers reçus.
abstract interface class ReceivedFiles {
  /// [expectedBytes] permet de refuser d'avance si la place manque.
  /// Commence un lot, invisible tant qu'il n'est pas confirmé.
  Future<ReceivedBatch> begin(int expectedBytes);

  /// Emplacement en clair, par exemple « Téléchargements/KATCHI ».
  String get label;

  /// Montre les fichiers reçus dans l'outil du système.
  Future<void> reveal();
  bool get canReveal;
}

abstract interface class ReceivedBatch {
  Future<ReceivedOutput> createFile(String path);
  Future<void> createFolder(String path);

  /// Rend tout le lot visible, sans rien écraser.
  Future<void> commit();

  /// Efface tout le lot.
  Future<void> discard();
}

abstract interface class ReceivedOutput {
  Future<void> write(Uint8List bytes);
  Future<void> close();
}

/// Dossier ordinaire : ordinateurs, iOS et anciens Android.
class DirectoryReceivedFiles implements ReceivedFiles {
  DirectoryReceivedFiles({
    required this.locate,
    required this.label,
    required this.open,
  });

  final Future<Directory> Function() locate;
  final Future<void> Function(Directory)? open;

  @override
  final String label;

  static const _prefix = '.katchi-';
  static const _suffix = '.partiel';

  @override
  Future<ReceivedBatch> begin(int expectedBytes) async {
    final root = await locate();
    await root.create(recursive: true);
    await _removeLeftovers(root);
    final free = freeSpace(root.path);
    if (free != null && free < expectedBytes) throw const StorageFull();
    final id = DateTime.now().microsecondsSinceEpoch;
    final temporary = Directory('${root.path}/$_prefix$id$_suffix');
    await temporary.create();
    return _DirectoryBatch(root, temporary);
  }

  @override
  bool get canReveal => open != null;

  @override
  Future<void> reveal() async {
    final root = await locate();
    await root.create(recursive: true);
    await open?.call(root);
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

class _DirectoryBatch implements ReceivedBatch {
  _DirectoryBatch(this._root, this._temporary);

  final Directory _root;
  final Directory _temporary;
  final _topLevel = <String>{};

  String _place(String path) {
    _topLevel.add(path.split('/').first);
    return '${_temporary.path}/$path';
  }

  @override
  Future<ReceivedOutput> createFile(String path) async {
    final file = File(_place(path));
    await file.parent.create(recursive: true);
    return _FileOutput(await file.open(mode: FileMode.writeOnly));
  }

  @override
  Future<void> createFolder(String path) =>
      Directory(_place(path)).create(recursive: true);

  @override
  Future<void> commit() async {
    final moved = <FileSystemEntity>[];
    try {
      for (final name in _topLevel) {
        var target = name;
        for (var i = 2; await _exists('${_root.path}/$target'); i++) {
          target = numberedName(name, i);
        }
        final source = '${_temporary.path}/$name';
        final destination = '${_root.path}/$target';
        moved.add(
          await FileSystemEntity.isDirectory(source)
              ? await Directory(source).rename(destination)
              : await File(source).rename(destination),
        );
      }
    } on FileSystemException {
      // Tout ou rien : reprendre ce qui était déjà en place.
      for (final item in moved) {
        await item.delete(recursive: true);
      }
      rethrow;
    }
    await discard();
  }

  static Future<bool> _exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  @override
  Future<void> discard() async {
    try {
      await _temporary.delete(recursive: true);
    } on FileSystemException {
      // Sera effacé au prochain lot.
    }
  }
}

class _FileOutput implements ReceivedOutput {
  _FileOutput(this._file);

  final RandomAccessFile _file;

  @override
  Future<void> write(Uint8List bytes) => _file.writeFrom(bytes);

  @override
  Future<void> close() => _file.close();
}
