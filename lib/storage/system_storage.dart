import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models/device.dart';
import 'android_files.dart';
import 'received_files.dart';

/// Emplacement des fichiers reçus sur chaque système. Le tableau est dans
/// docs/protocol/transfert.md.
Future<ReceivedFiles> systemReceivedFiles(DevicePlatform platform) async {
  switch (platform) {
    case DevicePlatform.android:
      if (await androidSdk() >= mediaStoreSdk) {
        return const MediaStoreReceivedFiles();
      }
      return DirectoryReceivedFiles(
        label: 'le dossier de KATCHI',
        locate: () async => (await getExternalStorageDirectory())!,
        // Aucun outil commun ne sait ouvrir ce dossier sur ces versions.
        open: null,
      );
    case DevicePlatform.ios:
      return DirectoryReceivedFiles(
        label: 'Fichiers, Sur mon iPhone, KATCHI',
        locate: getApplicationDocumentsDirectory,
        open: (folder) =>
            _launch(folder.uri.replace(scheme: 'shareddocuments')),
      );
    case DevicePlatform.macos || DevicePlatform.windows:
      return DirectoryReceivedFiles(
        label: 'Téléchargements/KATCHI',
        locate: () async {
          final downloads = await getDownloadsDirectory();
          return Directory('${downloads!.path}/KATCHI');
        },
        open: (folder) => _launch(folder.uri),
      );
  }
}

Future<void> _launch(Uri uri) async {
  if (!await launchUrl(uri)) throw const StorageDenied();
}
