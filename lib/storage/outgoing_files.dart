import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:image_picker/image_picker.dart';
import 'package:saf_util/saf_util.dart';

import '../core/models/file_item.dart';
import '../transfer/engine/send_task.dart';
import '../transfer/protocol/manifest.dart';
import 'android_files.dart';
import 'app_library.dart';

/// Fichier ou dossier choisi, avec tout ce qu'il faut lire pour l'envoyer.
class OutgoingItem {
  const OutgoingItem({required this.item, required this.files});

  final FileItem item;
  final List<SourceFile> files;
}

/// Le dossier choisi dépasse ce qu'un transfert accepte.
class TooManyFiles implements Exception {
  const TooManyFiles();
}

/// Ce que la personne cherche, pour n'ouvrir que les fichiers utiles.
enum PickKind { any, photos, videos, music, documents, apps }

/// Sélecteurs du système. KATCHI ne lit que ce que la personne a choisi.
abstract interface class OutgoingFiles {
  /// Vide si la personne renonce.
  Future<List<OutgoingItem>> pickFiles(PickKind kind);

  /// Photo, vidéo, musique ou application touchée dans KATCHI.
  OutgoingItem fromMedia(FileItem item);

  /// Nul si la personne renonce.
  Future<OutgoingItem?> pickFolder();

  /// Éléments déposés dans la fenêtre, donnés par une autre application ou
  /// déjà reçus.
  Future<List<OutgoingItem>> fromPaths(List<String> paths);
}

class SystemOutgoingFiles implements OutgoingFiles {
  const SystemOutgoingFiles();

  static const _types = {
    PickKind.photos: XTypeGroup(
      label: 'Photos',
      extensions: ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp', 'svg'],
      uniformTypeIdentifiers: ['public.image'],
    ),
    PickKind.videos: XTypeGroup(
      label: 'Vidéos',
      extensions: ['mp4', 'mov', 'mkv', 'avi', 'webm', '3gp', 'm4v'],
      uniformTypeIdentifiers: ['public.movie'],
    ),
    PickKind.music: XTypeGroup(
      label: 'Musique',
      extensions: ['mp3', 'm4a', 'wav', 'aac', 'ogg', 'flac', 'opus'],
      uniformTypeIdentifiers: ['public.audio'],
    ),
    PickKind.apps: XTypeGroup(
      label: 'Applications',
      extensions: ['apk', 'apks', 'xapk', 'exe', 'msi', 'dmg', 'pkg'],
    ),
  };

  @override
  Future<List<OutgoingItem>> pickFiles(PickKind kind) async {
    // Sur iPhone, photos et vidéos vivent dans Photos et non dans Fichiers.
    if (Platform.isIOS) {
      final library = ImagePicker();
      final picked = switch (kind) {
        PickKind.photos => await library.pickMultiImage(),
        PickKind.videos => await library.pickMultiVideo(),
        _ => null,
      };
      if (picked != null) {
        return fromPaths([for (final file in picked) file.path]);
      }
    }
    final files = await openFiles(acceptedTypeGroups: [?_types[kind]]);
    return fromPaths([for (final file in files) file.path]);
  }

  @override
  OutgoingItem fromMedia(FileItem item) => throw UnsupportedError('média');

  @override
  Future<OutgoingItem?> pickFolder() async {
    final path = await getDirectoryPath();
    return path == null ? null : (await fromPaths([path])).firstOrNull;
  }

  @override
  Future<List<OutgoingItem>> fromPaths(List<String> paths) async => [
    for (final path in paths)
      if (await FileSystemEntity.isDirectory(path))
        await _folder(Directory(path))
      else
        await _file(File(path)),
  ];

  static String _name(FileSystemEntity entity) => outgoingName(
    entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '/'),
  );

  static Future<OutgoingItem> _file(File file) async {
    final name = _name(file);
    final size = await file.length();
    return OutgoingItem(
      item: FileItem.file(id: file.path, name: name, bytes: size),
      files: [
        SourceFile(entry: ManifestEntry.file(name, size), open: file.openRead),
      ],
    );
  }

  static Future<OutgoingItem> _folder(Directory root) async {
    final files = <SourceFile>[];
    Future<void> visit(Directory folder, String path) async {
      // Les raccourcis ne sont pas suivis : ils peuvent former une boucle ou
      // sortir du dossier choisi.
      final children = await folder.list(followLinks: false).toList();
      final before = files.length;
      for (final child in children) {
        final childPath = '$path/${_name(child)}';
        if (child is Directory) {
          await visit(child, childPath);
        } else if (child is File) {
          files.add(
            SourceFile(
              entry: ManifestEntry.file(childPath, await child.length()),
              open: child.openRead,
            ),
          );
        }
        if (files.length > maxManifestEntries) throw const TooManyFiles();
      }
      if (files.length == before) {
        files.add(_emptyFolder(path));
      }
    }

    await visit(root, _name(root));
    return _folderItem(root.path, _name(root), files);
  }
}

/// Sélecteurs d'Android, qui donnent des documents et non des chemins.
class AndroidOutgoingFiles implements OutgoingFiles {
  const AndroidOutgoingFiles();

  static final _picker = SafUtil();

  static const _mimes = {
    PickKind.photos: ['image/*'],
    PickKind.videos: ['video/*'],
    PickKind.music: ['audio/*'],
    PickKind.apps: ['application/vnd.android.package-archive'],
  };

  @override
  OutgoingItem fromMedia(FileItem item) {
    if (item is InstalledApp) {
      final single = item.parts.length == 1;
      return OutgoingItem(
        item: item,
        files: [
          for (final part in item.parts)
            SourceFile(
              entry: ManifestEntry.file(
                single ? item.name : '${item.name}/${outgoingName(part.name)}',
                part.bytes,
              ),
              open: File(part.path).openRead,
            ),
        ],
      );
    }
    return OutgoingItem(
      item: item,
      files: [
        SourceFile(
          entry: ManifestEntry.file(item.name, item.bytes),
          open: (start) => readAndroidDocument(item.id, start: start),
        ),
      ],
    );
  }

  @override
  Future<List<OutgoingItem>> pickFiles(PickKind kind) async => [
    for (final document
        in await _picker.pickFiles(mimeTypes: _mimes[kind]) ??
            <SafDocumentFile>[])
      OutgoingItem(
        item: FileItem.file(
          id: document.uri,
          name: outgoingName(document.name),
          bytes: document.length,
        ),
        files: [_source(document, outgoingName(document.name))],
      ),
  ];

  @override
  Future<OutgoingItem?> pickFolder() async {
    final root = await _picker.pickDirectory();
    if (root == null) return null;
    final files = <SourceFile>[];
    Future<void> visit(String uri, String path) async {
      final before = files.length;
      for (final child in await _picker.list(uri)) {
        final childPath = '$path/${outgoingName(child.name)}';
        if (child.isDir) {
          await visit(child.uri, childPath);
        } else {
          files.add(_source(child, childPath));
        }
        if (files.length > maxManifestEntries) throw const TooManyFiles();
      }
      if (files.length == before) files.add(_emptyFolder(path));
    }

    final name = outgoingName(root.name);
    await visit(root.uri, name);
    return _folderItem(root.uri, name, files);
  }

  /// Fichiers donnés par une autre application, ou déjà reçus.
  @override
  Future<List<OutgoingItem>> fromPaths(List<String> paths) async => [
    for (final path in paths)
      if (path.startsWith('content:'))
        await _document(path)
      else
        ...await const SystemOutgoingFiles().fromPaths([path]),
  ];

  static Future<OutgoingItem> _document(String uri) async {
    final document = await describeAndroidDocument(uri);
    final name = outgoingName(document.name);
    return OutgoingItem(
      item: FileItem.file(id: uri, name: name, bytes: document.bytes),
      files: [
        SourceFile(
          entry: ManifestEntry.file(name, document.bytes),
          open: (start) => readAndroidDocument(uri, start: start),
        ),
      ],
    );
  }

  static SourceFile _source(SafDocumentFile document, String path) =>
      SourceFile(
        entry: ManifestEntry.file(path, max(0, document.length)),
        open: (start) => readAndroidDocument(document.uri, start: start),
      );
}

SourceFile _emptyFolder(String path) => SourceFile(
  entry: ManifestEntry.emptyFolder(path),
  open: (_) => const Stream.empty(),
);

OutgoingItem _folderItem(String id, String name, List<SourceFile> files) {
  final real = files.where((file) => !file.entry.isFolder);
  return OutgoingItem(
    item: FileItem.folder(
      id: id,
      name: name,
      bytes: real.fold(0, (sum, file) => sum + file.entry.size),
      childCount: real.length,
    ),
    files: files,
  );
}

/// Nom tel qu'il peut voyager : le destinataire refuserait les caractères de
/// contrôle, et la barre oblique sépare les dossiers.
String outgoingName(String name) =>
    name.replaceAll(RegExp(r'[/\x00-\x1F\x7F]'), '_');

/// Réunit la sélection. Deux éléments du même nom restent séparés.
List<SourceFile> mergeOutgoing(List<OutgoingItem> items) {
  final used = <String>{};
  final result = <SourceFile>[];
  for (final OutgoingItem(:item, :files) in items) {
    var name = item.name;
    for (var i = 2; !used.add(name.toLowerCase()); i++) {
      name = numberedName(item.name, i);
    }
    for (final SourceFile(:entry, :open) in files) {
      final path = name + entry.path.substring(item.name.length);
      result.add(
        SourceFile(
          entry: entry.isFolder
              ? ManifestEntry.emptyFolder(path)
              : ManifestEntry.file(path, entry.size),
          open: open,
        ),
      );
    }
  }
  return result;
}
