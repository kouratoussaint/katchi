import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/devices/devices_page.dart';
import '../features/devices/trusted_devices_page.dart';
import '../features/home/home_page.dart';
import '../features/pairing/scan_page.dart';
import '../features/receive/incoming_requests_page.dart';
import '../features/receive/receive_page.dart';
import '../features/receive/without_wifi_page.dart';
import '../features/send/recipient_page.dart';
import '../features/send/send_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transfers/transfers_page.dart';
import 'app_shell.dart';
import 'destinations.dart';

abstract final class AppRoutes {
  static const recipient = '/envoyer/destinataire';
  static const scanner = '/appareils/scanner';
  static const incomingRequests = '/recevoir/demandes';
  static const withoutWifi = '/recevoir/sans-wifi';
  static const trustedDevices = '/reglages/appareils-de-confiance';
}

/// Le catalogue d'états s'en sert pour ouvrir un écran précis.
final initialLocationProvider = Provider<String>(
  (ref) => AppDestination.home.path,
);

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.watch(initialLocationProvider),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          for (final destination in AppDestination.values)
            StatefulShellBranch(routes: [_routeFor(destination)]),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

GoRoute _routeFor(AppDestination destination) => switch (destination) {
  AppDestination.home => GoRoute(
    path: destination.path,
    builder: (context, state) => const HomePage(),
  ),
  AppDestination.send => GoRoute(
    path: destination.path,
    builder: (context, state) => const SendPage(),
    routes: [
      GoRoute(
        path: 'destinataire',
        builder: (context, state) => const RecipientPage(),
      ),
    ],
  ),
  AppDestination.receive => GoRoute(
    path: destination.path,
    builder: (context, state) => const ReceivePage(),
    routes: [
      GoRoute(
        path: 'demandes',
        builder: (context, state) => const IncomingRequestsPage(),
      ),
      GoRoute(
        path: 'sans-wifi',
        builder: (context, state) => const WithoutWifiPage(),
      ),
    ],
  ),
  AppDestination.transfers => GoRoute(
    path: destination.path,
    builder: (context, state) => const TransfersPage(),
  ),
  AppDestination.devices => GoRoute(
    path: destination.path,
    builder: (context, state) => const DevicesPage(),
    routes: [
      GoRoute(path: 'scanner', builder: (context, state) => const ScanPage()),
    ],
  ),
  AppDestination.settings => GoRoute(
    path: destination.path,
    builder: (context, state) => const SettingsPage(),
    routes: [
      GoRoute(
        path: 'appareils-de-confiance',
        builder: (context, state) => const TrustedDevicesPage(),
      ),
    ],
  ),
};
