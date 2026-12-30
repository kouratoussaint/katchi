import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' show ImageDescriptor, ImmutableBuffer;

import 'package:flutter/services.dart';

import '../core/models/device.dart';
import '../core/models/file_item.dart';
import 'android_files.dart';
import 'office_preview.dart';
import 'windows_previews.dart';

/// Aperçu d'un fichier : sa première page, une image de la vidéo, sa pochette.
///
/// C'est le système qui le prépare, sur l'appareil. Réservé aux fichiers
/// choisis ici, ou reçus après accord.
abstract interface class Previews {
  /// Nul si le système ne sait pas faire : l'icône reste.
  Future<Uint8List?> of(FileItem item);
}

class SystemPreviews implements Previews {
  SystemPreviews(this._platform);

  final DevicePlatform _platform;

  static const _channel = MethodChannel('katchi/previews');

  /// Côté le plus long, en points.
  static const _size = 384;

  static const _places = 2;
  static const _patience = Duration(seconds: 20);

  var _busy = 0;
  final _waiting = <Completer<void>>[];

  @override
  Future<Uint8List?> of(FileItem item) async {
    if (!item.kind.hasPreview) return null;
    if (_busy >= _places) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _busy++;
    }
    try {
      return await _make(item).timeout(_patience);
    } on Object {
      return null;
    } finally {
      // Le dernier demandé est celui qui est à l'écran.
      if (_waiting.isEmpty) {
        _busy--;
      } else {
        _waiting.removeLast().complete();
      }
    }
  }

  Future<Uint8List?> _make(FileItem item) async {
    final made = _platform == DevicePlatform.windows
        ? await windowsPreview(item.id, _size)
        : await _channel.invokeMethod<Uint8List>('preview', {
            'source': item.id,
            'kind': item.kind.name,
            'size': _size,
          });
    if (made != null || !item.kind.isOffice) return made;
    final image = await officePreview(_reader(item.id), item.bytes);
    return image != null && await _isSmall(image) ? image : null;
  }

  static ReadRange _reader(String source) => source.startsWith('content://')
      ? (start, length) async {
          final bytes = BytesBuilder(copy: false);
          await for (final block in readAndroidDocument(
            source,
            start: start,
            blockSize: length,
          )) {
            bytes.add(block);
            if (bytes.length >= length) break;
          }
          final all = bytes.takeBytes();
          return all.length > length
              ? Uint8List.sublistView(all, 0, length)
              : all;
        }
      : (start, length) async {
          final file = await File(source).open();
          try {
            await file.setPosition(start);
            return await file.read(length);
          } finally {
            await file.close();
          }
        };

  /// Quelques octets peuvent cacher une image démesurée.
  static Future<bool> _isSmall(Uint8List bytes) async {
    final buffer = await ImmutableBuffer.fromUint8List(bytes);
    try {
      final image = await ImageDescriptor.encoded(buffer);
      try {
        return image.width * image.height <= 16 * 1000 * 1000;
      } finally {
        image.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }
}
