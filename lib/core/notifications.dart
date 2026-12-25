import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_info.dart';

/// Notifications du système, affichées seulement quand KATCHI n'est pas sous
/// les yeux de la personne. Elles ne citent aucun nom de fichier.
abstract interface class SystemNotifications {
  /// Demande l'autorisation si le système l'exige et ne l'a pas déjà fait.
  Future<void> prepare();
  Future<void> show(KatchiNotification kind, String title, String body);
  Future<void> dismiss(KatchiNotification kind);
}

enum KatchiNotification { request, result }

class LocalNotifications implements SystemNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  static const _channelId = 'transferts';

  @override
  Future<void> prepare() => _quietly(() => _ready ??= _prepare());

  Future<void> _prepare() async {
    const apple = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
        iOS: apple,
        macOS: apple,
        windows: WindowsInitializationSettings(
          appName: AppInfo.name,
          appUserModelId: 'FasoSoft.Katchi',
          guid: '6f1c5b0e-7d0a-4c56-9a43-5f6e2f1b8c7d',
          groupName: 'katchi',
        ),
      ),
    );
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  @override
  Future<void> show(KatchiNotification kind, String title, String body) =>
      _quietly(() async {
        await prepare();
        await _plugin.show(
          id: kind.index,
          title: title,
          body: body,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              _channelId,
              'Transferts',
              channelDescription: 'Demandes reçues et transferts achevés',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(),
            macOS: DarwinNotificationDetails(),
          ),
        );
      });

  @override
  Future<void> dismiss(KatchiNotification kind) =>
      _quietly(() => _plugin.cancel(id: kind.index));

  /// Une notification impossible ne doit jamais gêner un transfert : tout est
  /// aussi écrit dans l'application.
  static Future<void> _quietly(Future<void>? Function() action) async {
    try {
      await action();
    } on Object {
      // Refusée, ou absente de ce système.
    }
  }
}
