enum FileKind {
  folder,
  image,
  video,
  audio,
  archive,
  app,
  pdf,
  presentation,
  spreadsheet,
  document,
  other;

  static const _extensions = {
    image: {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'bmp', 'svg'},
    video: {'mp4', 'mov', 'mkv', 'avi', 'webm', '3gp', 'm4v'},
    audio: {'mp3', 'm4a', 'wav', 'aac', 'ogg', 'flac', 'opus'},
    archive: {'zip', 'rar', '7z', 'tar', 'gz'},
    app: {'apk', 'apks', 'xapk', 'exe', 'msi', 'dmg', 'pkg'},
    pdf: {'pdf'},
    presentation: {'ppt', 'pptx', 'odp', 'key'},
    spreadsheet: {'xls', 'xlsx', 'ods', 'csv'},
    document: {'doc', 'docx', 'odt', 'txt', 'rtf', 'md'},
  };

  factory FileKind.fromName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0) return other;
    final extension = name.substring(dot + 1).toLowerCase();
    for (final MapEntry(:key, :value) in _extensions.entries) {
      if (value.contains(extension)) return key;
    }
    return other;
  }

  /// Ce qui peut se reconnaître à l'image.
  bool get hasPreview => switch (this) {
    image || video || audio => true,
    _ => isDocument,
  };

  /// Document fait d'une archive, qui contient parfois son propre aperçu.
  bool get isOffice => isDocument && this != pdf;

  bool get isDocument => switch (this) {
    pdf || presentation || spreadsheet || document => true,
    _ => false,
  };
}

class FileItem {
  FileItem.file({required this.id, required this.name, required this.bytes})
    : kind = FileKind.fromName(name),
      childCount = null;

  const FileItem.folder({
    required this.id,
    required this.name,
    required this.bytes,
    required int this.childCount,
  }) : kind = FileKind.folder;

  /// Application d'Android, même faite de plusieurs fichiers.
  const FileItem.app({
    required this.id,
    required this.name,
    required this.bytes,
  }) : kind = FileKind.app,
       childCount = null;

  final String id;
  final String name;
  final int bytes;
  final FileKind kind;

  /// Nombre d'éléments, pour un dossier seulement.
  final int? childCount;
}

int totalBytes(Iterable<FileItem> items) =>
    items.fold(0, (total, item) => total + item.bytes);
