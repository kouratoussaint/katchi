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
    throw switch (error.code) {
      'full' => const StorageFull(),
      'missing' => const MissingFile(),
      'viewer' => const NoViewer(),
      _ => const StorageDenied(),
    };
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

  /// Emplacement d'un dossier. Un fichier est désigné par son adresse
  /// « content: ».
  static const _folder = 'dossier:';

  @override
  Future<ReceivedBatch> begin(
    int expectedBytes, {
    Map<String, String> places = const {},
  }) async {
    final free = freeSpace('/storage/emulated/0');
    if (free != null && free < expectedBytes) throw const StorageFull();
    await _call<void>('begin', {
      for (final MapEntry(key: root, value: place) in places.entries)
        if (place.startsWith(_folder)) root: place.substring(_folder.length),
    });
    return _MediaStoreBatch({...places});
  }

  @override
  bool get canReveal => true;

  @override
  Future<void> reveal() => _call<void>('reveal');

  @override
  Future<bool> exists(String place) async =>
      (await _call<bool>('exists', place))!;

  @override
  Future<void> open(String place) => _call<void>('open', place);

  @override
  Future<String?> source(String place) async {
    if (place.startsWith(_folder)) return null;
    if (!await exists(place)) throw const MissingFile();
    return place;
  }
}

class _MediaStoreBatch implements ReceivedBatch {
  _MediaStoreBatch(this.places);

  @override
  final Map<String, String> places;

  void _placed(String path, String? place) =>
      places[path.split('/').first] = place!;

  @override
  Future<ReceivedOutput> createFile(String path, {bool grouped = false}) async {
    await _call<void>('create', path);
    return _MediaStoreOutput(
      grouped
          ? () => _call<void>('close')
          : () async => _placed(path, await _call<String>('keep')),
    );
  }

  @override
  Future<void> createFolder(String path) async =>
      _placed(path, await _call<String>('createFolder', path));

  @override
  Future<void> keepGroup(String root) async =>
      _placed(root, await _call<String>('keepGroup', root));

  @override
  Future<void> close() => _call<void>('discard');
}

class _MediaStoreOutput implements ReceivedOutput {
  const _MediaStoreOutput(this._keep);

  final Future<void> Function() _keep;

  @override
  Future<void> write(Uint8List bytes) => _call<void>('write', bytes);

  @override
  Future<void> keep() => _keep();

  @override
  Future<void> close() => _call<void>('close');
}

/// Fichier donné par une autre application, ou déjà reçu.
typedef AndroidDocument = ({String uri, String name, int bytes});

Future<AndroidDocument> describeAndroidDocument(String uri) async {
  final found = (await _call<Map<Object?, Object?>>('describe', uri))!;
  return (
    uri: uri,
    name: found['name']! as String,
    bytes: (found['bytes']! as num).toInt(),
  );
}

/// Anciens Android : KATCHI prête le fichier à l'application qui l'ouvre.
Future<void> openAndroidFile(String path) => _call<void>('openPath', path);
