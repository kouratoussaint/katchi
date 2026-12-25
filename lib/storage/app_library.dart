import 'package:flutter/services.dart';

import '../core/models/file_item.dart';
import '../network/pairing/pairing_models.dart';
import 'outgoing_files.dart';

/// Un des fichiers qui composent une application installée.
typedef AppPart = ({String name, String path, int bytes});

/// Application installée sur ce téléphone, prête à être envoyée.
class InstalledApp extends FileItem {
  InstalledApp({
    required this.package,
    required this.label,
    required this.parts,
  }) : super.app(
         id: '$prefix$package',
         // Seule, elle voyage comme un fichier ; en morceaux, comme un dossier.
         name: parts.length == 1
             ? '${outgoingName(label)}.apk'
             : outgoingName(label),
         bytes: parts.fold(0, (sum, part) => sum + part.bytes),
       );

  static const prefix = 'app:';

  final String package;
  final String label;
  final List<AppPart> parts;
}

enum AppState { fresh, update, installed }

/// Application reçue d'un proche, encore dans le dossier de KATCHI.
class ReceivedApp {
  const ReceivedApp({
    required this.id,
    required this.name,
    required this.bytes,
    required this.uris,
    required this.state,
    this.icon,
  });

  final String id;
  final String name;
  final int bytes;
  final List<String> uris;
  final AppState state;
  final Uint8List? icon;
}

enum InstallOutcome {
  installed(null),
  cancelled(null),
  incompatible('Cette application n’est pas faite pour ce téléphone.'),
  conflict(
    'Une autre version est déjà sur ce téléphone, et elles ne vont pas '
    'ensemble.',
  ),
  full('Il n’y a plus assez de place. Libérez-en un peu, puis réessayez.'),
  failed('Android n’a pas pu l’installer. Demandez-la de nouveau.');

  const InstallOutcome(this.problem);

  /// À dire à la personne, s'il y a un problème.
  final String? problem;
}

/// Applications du téléphone. Android seulement : les autres systèmes ne
/// laissent ni les copier ni les installer.
abstract interface class AppLibrary {
  Future<List<InstalledApp>> installed();
  Future<Uint8List?> icon(String package);
  Future<List<ReceivedApp>> received();

  /// Vrai si Android laisse KATCHI proposer une installation.
  Future<bool> canInstall();

  /// Ouvre le réglage correspondant, puis donne la réponse.
  Future<bool> askInstall();

  /// Android demande toujours lui-même confirmation.
  Future<InstallOutcome> install(ReceivedApp app);
}

class AndroidAppLibrary implements AppLibrary {
  const AndroidAppLibrary();

  static const _channel = MethodChannel('katchi/apps');

  static Future<List<Map<Object?, Object?>>> _list(String method) async =>
      (await _channel.invokeListMethod<Map<Object?, Object?>>(method))!;

  @override
  Future<List<InstalledApp>> installed() async => [
    for (final app in await _list('list'))
      InstalledApp(
        package: app['package']! as String,
        label: _name(app['name']),
        parts: [
          for (final part in (app['parts']! as List).cast<Map>())
            (
              name: part['name'] as String,
              path: part['path'] as String,
              bytes: (part['bytes'] as num).toInt(),
            ),
        ],
      ),
  ];

  @override
  Future<Uint8List?> icon(String package) =>
      _channel.invokeMethod<Uint8List>('icon', package);

  @override
  Future<List<ReceivedApp>> received() async => [
    for (final app in await _list('received'))
      ReceivedApp(
        id: app['id']! as String,
        name: _name(app['name']),
        bytes: (app['bytes']! as num).toInt(),
        uris: (app['uris']! as List).cast<String>(),
        icon: app['icon'] as Uint8List?,
        state: switch (app['state']) {
          'installed' => AppState.installed,
          'update' => AppState.update,
          _ => AppState.fresh,
        },
      ),
  ];

  /// Un nom d'application est un texte libre : il est nettoyé et raccourci.
  static String _name(Object? raw) =>
      cleanDeviceName(raw as String? ?? '') ?? 'Application';

  @override
  Future<bool> canInstall() async =>
      (await _channel.invokeMethod<bool>('canInstall'))!;

  @override
  Future<bool> askInstall() async =>
      (await _channel.invokeMethod<bool>('askInstall'))!;

  @override
  Future<InstallOutcome> install(ReceivedApp app) async {
    try {
      final answer = await _channel.invokeMethod<String>('install', app.uris);
      return InstallOutcome.values.asNameMap()[answer] ?? InstallOutcome.failed;
    } on PlatformException {
      return InstallOutcome.failed;
    }
  }
}
