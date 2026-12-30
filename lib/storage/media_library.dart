import 'package:flutter/services.dart';

import '../core/models/file_item.dart';
import 'outgoing_files.dart';

/// Catégories que le téléphone sait lister.
enum MediaKind { all, image, video, audio }

enum MediaAccess {
  all,

  /// La personne n'a donné accès qu'à certaines photos.
  some,
  none,
}

/// Photo, vidéo ou musique du téléphone.
class MediaItem {
  MediaItem({
    required String uri,
    required String name,
    required int bytes,
    this.duration,
  }) : file = FileItem.file(id: uri, name: name, bytes: bytes);

  final FileItem file;
  final Duration? duration;
}

/// Accès aux médias du téléphone. Rien n'est lu avant l'autorisation.
abstract interface class MediaLibrary {
  Future<MediaAccess> access(MediaKind kind);
  Future<MediaAccess> request(MediaKind kind);

  /// Du plus récent au plus ancien. [search] ne garde que les noms qui le
  /// contiennent.
  Future<List<MediaItem>> list(
    MediaKind kind, {
    required int offset,
    required int limit,
    String search = '',
  });

  /// Nulle si le téléphone n'en a pas.
  Future<Uint8List?> thumbnail(String uri, int size);
}

class AndroidMediaLibrary implements MediaLibrary {
  const AndroidMediaLibrary();

  static const _access = MethodChannel('katchi/media_access');
  static const _media = MethodChannel('katchi/media');

  @override
  Future<MediaAccess> access(MediaKind kind) => _ask('access', kind);

  @override
  Future<MediaAccess> request(MediaKind kind) => _ask('request', kind);

  static Future<MediaAccess> _ask(String method, MediaKind kind) async =>
      MediaAccess.values.byName(
        (await _access.invokeMethod<String>(method, kind.name))!,
      );

  @override
  Future<List<MediaItem>> list(
    MediaKind kind, {
    required int offset,
    required int limit,
    String search = '',
  }) async {
    final found = await _media.invokeListMethod<Map<Object?, Object?>>('list', {
      'kind': kind.name,
      'offset': offset,
      'limit': limit,
      'search': search,
    });
    return [
      for (final item in found!)
        MediaItem(
          uri: item['uri']! as String,
          name: outgoingName(item['name']! as String),
          bytes: (item['bytes']! as num).toInt(),
          duration: switch (item['duration']) {
            final num ms when ms > 0 => Duration(milliseconds: ms.toInt()),
            _ => null,
          },
        ),
    ];
  }

  @override
  Future<Uint8List?> thumbnail(String uri, int size) =>
      _media.invokeMethod<Uint8List>('thumbnail', {'uri': uri, 'size': size});
}
