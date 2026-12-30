import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app_info.dart';

/// Notifications du système, affichées seulement quand KATCHI n'est pas sous
/// les yeux de la personne. Elles ne citent aucun nom de fichier.
abstract interface class SystemNotifications {
  /// Demande l'autorisation si le système l'exige et ne l'a pas déjà fait.
  Future<void> prepare();

  /// [request] désigne une demande : la notification propose de l'accepter.
  Future<void> show(
    KatchiNotification kind,
    String title,
    String body, {
    String? request,
  });
  Future<void> dismiss(KatchiNotification kind);

  /// Demandes acceptées depuis leur notification.
  Stream<String> get accepted;
}

enum KatchiNotification { request, result }

class LocalNotifications implements SystemNotifications {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void>? _ready;

  final _accepted = StreamController<String>.broadcast();

  static const _channelId = 'transferts';
  static const _accept = 'accepter';
  static const _requests = 'demande';

  @override
  Stream<String> get accepted => _accepted.stream;

  @override
  Future<void> prepare() => _quietly(() => _ready ??= _prepare());

  Future<void> _prepare() async {
    final apple = DarwinInitializationSettings(
      notificationCategories: [
        DarwinNotificationCategory(
          _requests,
          actions: [
            DarwinNotificationAction.plain(
              _accept,
              'Accepter',
              options: {DarwinNotificationActionOption.foreground},
            ),
          ],
        ),
      ],
    );
    await _plugin.initialize(
      onDidReceiveNotificationResponse: (response) {
        if (response.actionId == _accept) {
          _accepted.add(response.payload ?? '');
        }
      },
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('ic_notification'),
        iOS: apple,
        macOS: apple,
        windows: const WindowsInitializationSettings(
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
  Future<void> show(
    KatchiNotification kind,
    String title,
    String body, {
    String? request,
  }) => _quietly(() async {
    await prepare();
    await _plugin.show(
      id: kind.index,
      title: title,
      body: body,
      payload: request,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Transferts',
          channelDescription: 'Demandes reçues et transferts achevés',
          importance: Importance.high,
          priority: Priority.high,
          actions: [
            if (request != null)
              const AndroidNotificationAction(
                _accept,
                'Accepter',
                // La réception se suit à l'écran.
                showsUserInterface: true,
              ),
          ],
        ),
        iOS: DarwinNotificationDetails(
          categoryIdentifier: request == null ? null : _requests,
        ),
        macOS: DarwinNotificationDetails(
          categoryIdentifier: request == null ? null : _requests,
        ),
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
