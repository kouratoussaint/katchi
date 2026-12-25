import 'package:flutter/services.dart';

import 'free_space.dart';
import 'received_files.dart';

const _channel = MethodChannel('katchi/files');

/// Version d'Android. MediaStore accepte les téléchargements à partir de 29.
Future<int> androidSdk() async => (await _channel.invokeMethod<int>('sdk'))!;

const mediaStoreSdk = 29;

Future<T?> _call<T>(String method, [Object? arguments]) async {
  try {
    return await _channel.invokeMethod<T>(method, arguments);
  } on PlatformException catch (error) {
    throw error.code == 'full' ? const StorageFull() : const StorageDenied();
  }
}

/// Lit un document Android à la demande : le bloc suivant n'est lu que lorsque
/// le précédent a été consommé.
Stream<Uint8List> readAndroidDocument(
  String uri, {
  int start = 0,
  int blockSize = 1024 * 1024,
}) async* {
  final id = await _call<int>('openInput', {'uri': uri, 'start': start});
  try {
    while (true) {
      final block = await _call<Uint8List>('read', {
        'id': id,
        'count': blockSize,
      });
      if (block!.isEmpty) return;
      yield block;
    }
  } finally {
    await _call<void>('closeInput', id);
  }
}

/// Téléchargements/KATCHI, sans aucune autorisation (Android 10 et plus).
class MediaStoreReceivedFiles implements ReceivedFiles {
  const MediaStoreReceivedFiles();

  @override
  String get label => 'Téléchargements/KATCHI';

  @override
  Future<ReceivedBatch> begin(int expectedBytes) async {
    final free = freeSpace('/storage/emulated/0');
    if (free != null && free < expectedBytes) throw const StorageFull();
    await _call<void>('begin');
    return const _MediaStoreBatch();
  }

  @override
  bool get canReveal => true;

  @override
  Future<void> reveal() => _call<void>('reveal');
}

class _MediaStoreBatch implements ReceivedBatch {
  const _MediaStoreBatch();

  @override
  Future<ReceivedOutput> createFile(String path) async {
    await _call<void>('create', path);
    return const _MediaStoreOutput();
  }

  @override
  Future<void> createFolder(String path) => _call<void>('createFolder', path);

  @override
  Future<void> commit() => _call<void>('commit');

  @override
  Future<void> discard() => _call<void>('discard');
}

class _MediaStoreOutput implements ReceivedOutput {
  const _MediaStoreOutput();

  @override
  Future<void> write(Uint8List bytes) => _call<void>('write', bytes);

  @override
  Future<void> close() => _call<void>('close');
}
