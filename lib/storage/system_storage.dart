import 'dart:io';

import 'package:flutter/services.dart';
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
        openFolder: null,
        openFile: (file) => openAndroidFile(file.path),
      );
    case DevicePlatform.ios:
      return DirectoryReceivedFiles(
        label: 'Fichiers, Sur mon iPhone, KATCHI',
        locate: getApplicationDocumentsDirectory,
        openFolder: (folder) =>
            _launch(folder.uri.replace(scheme: 'shareddocuments')),
        openFile: (file) =>
            const MethodChannel('katchi/files').invokeMethod('view', file.path),
      );
    case DevicePlatform.macos || DevicePlatform.windows:
      return DirectoryReceivedFiles(
        label: 'Téléchargements/KATCHI',
        locate: () async {
          final downloads = await getDownloadsDirectory();
          return Directory('${downloads!.path}/KATCHI');
        },
        openFolder: (folder) => _launch(folder.uri),
        // Un programme reçu ne se lance jamais d'ici : seul son dossier
        // s'ouvre.
        openFile: (file) =>
            _launch(isProgram(file.path) ? file.parent.uri : file.uri),
      );
  }
}

const _programs = {
  // Windows
  'exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'ps1', 'vbs', 'vbe', 'js', 'jse', //
  'wsf', 'hta', 'lnk', 'reg', 'jar', 'cpl', 'msc', 'pif', 'url', 'msix', //
  'appx', 'chm', 'iso', 'img', 'vhd', 'vhdx',
  // macOS
  'app', 'command', 'tool', 'pkg', 'mpkg', 'dmg', 'scpt', 'workflow', 'sh', //
  'terminal', 'webloc', 'inetloc', 'fileloc', 'py', 'rb', 'pl',
};

/// Vrai pour ce qui s'exécute, ou peut lancer autre chose.
bool isProgram(String path) {
  final name = path.split(RegExp(r'[/\\]')).last.toLowerCase();
  final dot = name.lastIndexOf('.');
  // Sans extension, un fichier peut être un programme sur Mac.
  return dot < 1 || _programs.contains(name.substring(dot + 1).trim());
}

Future<void> _launch(Uri uri) async {
  if (!await launchUrl(uri)) throw const NoViewer();
}
