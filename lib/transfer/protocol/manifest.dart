import '../../core/models/file_item.dart';

/// Fichier ou dossier vide annoncé avant le transfert. [path] est relatif,
/// avec des barres obliques.
class ManifestEntry {
  const ManifestEntry.file(this.path, this.size) : assert(size >= 0);

  const ManifestEntry.emptyFolder(this.path) : size = -1;

  final String path;
  final int size;

  bool get isFolder => size < 0;
}

class InvalidManifest implements Exception {
  const InvalidManifest(this.reason);

  final String reason;

  @override
  String toString() => 'InvalidManifest($reason)';
}

const maxManifestEntries = 20000;
const _maxDepth = 32;
const _maxNameLength = 180;

final _control = RegExp(r'[\x00-\x1F\x7F]');

/// Interdits par Windows, et marques de sens d'écriture : elles peuvent cacher
/// la vraie extension d'un fichier.
final _forbidden = RegExp(
  '[<>:"\\\\|?*\u200E\u200F\u202A-\u202E\u2066-\u2069]',
);
final _reserved = RegExp(
  r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$',
  caseSensitive: false,
);

/// Contrôle et nettoie des chemins venus d'un autre appareil. Le résultat ne
/// peut pas sortir du dossier de réception et reste valable sur les quatre
/// systèmes. Deux chemins ne se confondent jamais, même sans tenir compte des
/// majuscules.
List<ManifestEntry> sanitizeManifest(List<ManifestEntry> entries) {
  if (entries.isEmpty) throw const InvalidManifest('vide');
  if (entries.length > maxManifestEntries) {
    throw const InvalidManifest('trop d’entrées');
  }
  final used = <String>{};
  return [
    for (final entry in entries)
      () {
        final path = _uniquePath(_cleanPath(entry.path), used);
        return entry.isFolder
            ? ManifestEntry.emptyFolder(path)
            : ManifestEntry.file(path, entry.size);
      }(),
  ];
}

String _cleanPath(String raw) {
  if (raw.contains(_control)) throw const InvalidManifest('caractère');
  final parts = raw.split('/');
  if (parts.length > _maxDepth) throw const InvalidManifest('profondeur');
  return parts.map(_cleanName).join('/');
}

String _cleanName(String raw) {
  if (raw.isEmpty || raw == '.' || raw == '..') {
    throw const InvalidManifest('chemin');
  }
  var name = raw.replaceAll(_forbidden, '_').replaceAll(RegExp(r'[. ]+$'), '');
  if (name.isEmpty || _reserved.hasMatch(name)) name = '_$name';
  if (name.runes.length > _maxNameLength) {
    final (stem, extension) = splitExtension(name);
    final kept = _maxNameLength - extension.runes.length;
    name = '${String.fromCharCodes(stem.runes.take(kept))}$extension';
  }
  return name;
}

String _uniquePath(String path, Set<String> used) {
  if (used.add(path.toLowerCase())) return path;
  final slash = path.lastIndexOf('/') + 1;
  for (var i = 2; ; i++) {
    final candidate =
        path.substring(0, slash) + numberedName(path.substring(slash), i);
    if (used.add(candidate.toLowerCase())) return candidate;
  }
}

/// « photo.jpg » et 2 donnent « photo (2).jpg ».
String numberedName(String name, int number) {
  final (stem, extension) = splitExtension(name);
  return '$stem ($number)$extension';
}

(String, String) splitExtension(String name) {
  final dot = name.lastIndexOf('.');
  final short = dot > 0 && name.length - dot <= 12;
  return short ? (name.substring(0, dot), name.substring(dot)) : (name, '');
}

/// Ce que la personne voit : un élément par fichier ou dossier principal.
List<FileItem> summarizeManifest(List<ManifestEntry> entries) {
  final folders = <String, (int, int)>{};
  // Une application en morceaux : « base.apk » et rien que des .apk à côté.
  final based = <String>{};
  final mixed = <String>{};
  final result = <String, FileItem?>{};
  for (final entry in entries) {
    final slash = entry.path.indexOf('/');
    final size = entry.isFolder ? 0 : entry.size;
    if (slash < 0 && !entry.isFolder) {
      result[entry.path] = FileItem.file(
        id: entry.path,
        name: entry.path,
        bytes: size,
      );
      continue;
    }
    final root = slash < 0 ? entry.path : entry.path.substring(0, slash);
    final inside = slash < 0 ? '' : entry.path.substring(slash + 1);
    if (inside == 'base.apk') based.add(root);
    if (inside.contains('/') || !inside.endsWith('.apk')) mixed.add(root);
    final (count, bytes) = folders[root] ?? (0, 0);
    folders[root] = (count + (entry.isFolder ? 0 : 1), bytes + size);
    result.putIfAbsent(root, () => null);
  }
  return [
    for (final MapEntry(:key, :value) in result.entries)
      value ??
          (based.contains(key) && !mixed.contains(key)
              ? FileItem.app(id: key, name: key, bytes: folders[key]!.$2)
              : FileItem.folder(
                  id: key,
                  name: key,
                  bytes: folders[key]!.$2,
                  childCount: folders[key]!.$1,
                )),
  ];
}

/// Pour chaque élément principal, dans l'ordre de la liste : fichiers rangés
/// parmi les [kept] premières entrées, et si l'élément est complet.
List<({int files, bool complete})> keptByItem(
  List<ManifestEntry> entries,
  int kept,
) {
  final items = <String, ({int files, bool complete})>{};
  for (final (i, entry) in entries.indexed) {
    final root = rootOf(entry.path);
    final (:files, :complete) = items[root] ?? (files: 0, complete: true);
    items[root] = (
      files: files + (i < kept && !entry.isFolder ? 1 : 0),
      complete: complete && i < kept,
    );
  }
  return [...items.values];
}

/// Élément principal auquel appartient un chemin.
String rootOf(String path) {
  final slash = path.indexOf('/');
  return slash < 0 ? path : path.substring(0, slash);
}
