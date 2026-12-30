import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../features/devices/devices_page.dart';
import '../features/groups/group_page.dart';
import '../features/groups/groups_page.dart';
import '../features/history/share_page.dart';
import '../features/home/home_page.dart';
import '../features/pairing/scan_page.dart';
import '../features/receive/help_page.dart';
import '../features/receive/receive_page.dart';
import '../features/send/bag_page.dart';
import '../features/send/recipient_page.dart';
import '../features/send/send_page.dart';
import '../features/settings/settings_page.dart';
import '../features/transfers/received_apps_page.dart';
import '../features/transfers/transfers_page.dart';
import 'app_shell.dart';
import 'destinations.dart';

abstract final class AppRoutes {
  static const bag = '/envoyer/sacoche';
  static const recipient = '/envoyer/sacoche/destinataire';
  static const sendScanner = '/envoyer/sacoche/destinataire/scanner';
  static const sendHelp = '/envoyer/sacoche/destinataire/aide';
  static const receiveHelp = '/recevoir/aide';
  static const scanner = '/appareils/scanner';
  static const devicesHelp = '/appareils/aide';
  static const groups = '/groupes';
  static const groupScanner = '/groupes/scanner';
  static String group(String id) => '/groupes/groupe/$id';
  static const trusted = '/reglages/appareils';
  static const privacy = '/reglages/confidentialite';
  static const about = '/reglages/a-propos';
  static const receivedApps = '/transferts/applications';

  /// Détail du dernier partage, puis d'un partage de la liste.
  static const lastShare = '/transferts/partage/dernier';
  static String share(int id) => '/transferts/partage/$id';
}

/// Le catalogue d'états s'en sert pour ouvrir un écran précis.
final initialLocationProvider = Provider<String>(
  (ref) => AppDestination.home.path,
);

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.watch(initialLocationProvider),
    // Une adresse inconnue ramène à l'accueil.
    onException: (_, _, router) => router.go(AppDestination.home.path),
    routes: [
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) =>
            SweepSwitcher(index: shell.currentIndex, children: children),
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

GoRoute _sub(String path, Widget page, [List<RouteBase> routes = const []]) =>
    GoRoute(
      path: path,
      routes: routes,
      pageBuilder: (context, state) => _sweep(state, page),
    );

GoRoute _share() => GoRoute(
  path: 'partage/:id',
  pageBuilder: (context, state) => _sweep(
    state,
    SharePage(
      id: int.tryParse(state.pathParameters['id']!),
      from: AppDestination.transfers.path,
    ),
  ),
);

/// Sous-page, ouverte et refermée par le même balayage que les sections.
Page<void> _sweep(GoRouterState state, Widget page) => CustomTransitionPage(
  key: state.pageKey,
  transitionDuration: const Duration(milliseconds: 420),
  reverseTransitionDuration: const Duration(milliseconds: 320),
  transitionsBuilder: (context, animation, _, child) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => ClipPath(
        clipper: animation.isCompleted
            ? null
            : SweepClipper(Curves.easeInOutCubic.transform(animation.value)),
        clipBehavior: animation.isCompleted ? Clip.none : Clip.antiAlias,
        child: child,
      ),
    );
  },
  child: page,
);

GoRoute _routeFor(AppDestination destination) => switch (destination) {
  AppDestination.home => GoRoute(
    path: destination.path,
    builder: (context, state) => const HomePage(),
    routes: [
      _sub('groupes', const GroupsPage(), [
        _sub('scanner', const ScanPage(use: ScanUse.group)),
        GoRoute(
          path: 'groupe/:id',
          pageBuilder: (context, state) =>
              _sweep(state, GroupPage(id: state.pathParameters['id']!)),
        ),
      ]),
    ],
  ),
  AppDestination.send => GoRoute(
    path: destination.path,
    builder: (context, state) => const SendPage(),
    routes: [
      // Le retour du téléphone doit suivre la flèche de l'écran.
      _sub('sacoche', const BagPage(), [
        _sub('destinataire', const RecipientPage(), [
          _sub('scanner', const ScanPage(use: ScanUse.send)),
          _sub('aide', const HelpPage(from: AppRoutes.recipient)),
        ]),
      ]),
    ],
  ),
  AppDestination.receive => GoRoute(
    path: destination.path,
    builder: (context, state) => const ReceivePage(),
    routes: [_sub('aide', HelpPage(from: destination.path))],
  ),
  AppDestination.transfers => GoRoute(
    path: destination.path,
    builder: (context, state) => const TransfersPage(),
    routes: [_sub('applications', const ReceivedAppsPage()), _share()],
  ),
  AppDestination.devices => GoRoute(
    path: destination.path,
    builder: (context, state) => const DevicesPage(),
    routes: [
      _sub('scanner', const ScanPage()),
      _sub('aide', HelpPage(from: destination.path)),
    ],
  ),
  AppDestination.settings => GoRoute(
    path: destination.path,
    builder: (context, state) => const SettingsPage(),
    routes: [
      _sub('appareils', const TrustedPage()),
      _sub('confidentialite', const PrivacyPage()),
      _sub('a-propos', const AboutKatchiPage()),
    ],
  ),
};
