import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/format.dart';
import '../../design_system/design_system.dart';
import '../../storage/app_library.dart';
import 'received_apps_state.dart';

/// Applications reçues d'un proche, à installer une par une.
class ReceivedAppsPage extends ConsumerStatefulWidget {
  const ReceivedAppsPage({super.key});

  @override
  ConsumerState<ReceivedAppsPage> createState() => _ReceivedAppsPageState();
}

class _ReceivedAppsPageState extends ConsumerState<ReceivedAppsPage> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onResume: () => ref.read(installProvider.notifier).resumed(),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final apps = ref.watch(receivedAppsProvider);
    final install = ref.watch(installProvider);
    final controller = ref.read(installProvider.notifier);
    final found = apps.value ?? const <ReceivedApp>[];
    final waiting = found.any((app) => app.state != AppState.installed);
    final (pose, text) = switch (install) {
      InstallState(needsPermission: _?) => (
        TchiPose.show,
        'Android veut votre accord pour que je puisse installer. Touchez '
            '«\u00A0Donner mon accord\u00A0», allumez l’interrupteur, puis revenez.',
      ),
      InstallState(:final problem?) => (TchiPose.sad, problem),
      InstallState(busy: _?) => (
        TchiPose.wait,
        'Je prépare tout. Android va vous poser une question.',
      ),
      _ when waiting => (
        TchiPose.offer,
        'Installez seulement ce que vous attendiez de votre proche.',
      ),
      _ when found.isNotEmpty => (TchiPose.cheer, 'Tout est installé\u00A0!'),
      _ when apps.isLoading => (TchiPose.seek, 'Un instant, je regarde…'),
      _ => (
        TchiPose.sleep,
        'Les applications envoyées par vos proches arriveront ici.',
      ),
    };
    return KatchiPage(
      title: 'Applications reçues',
      onBack: () => context.go(AppDestination.transfers.path),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: MaxWidth(
            480,
            child: TchiGuide(pose: pose, text: text, size: 104),
          ),
        ),
        const SizedBox(height: 12),
        if (install.needsPermission != null) ...[
          FilledButton(
            onPressed: controller.allow,
            child: const Text('Donner mon accord'),
          ),
          const SizedBox(height: 14),
        ],
        RowList(
          children: [
            for (final app in found)
              KatchiRow(
                leading: _Icon(app),
                title: app.name,
                subtitle: formatBytes(app.bytes),
                trailing: switch (app.state) {
                  _ when install.busy == app.id => SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: context.palette.accent,
                      semanticsLabel: 'Installation de ${app.name}',
                    ),
                  ),
                  AppState.installed => Text(
                    'Installée',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  _ => ReceiveButton(
                    label: app.state == AppState.update
                        ? 'Mettre à jour'
                        : 'Installer',
                    semanticLabel: 'Installer ${app.name}',
                    onPressed: install.busy == null
                        ? () => controller.install(app)
                        : null,
                  ),
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _Icon extends StatelessWidget {
  const _Icon(this.app);

  final ReceivedApp app;

  @override
  Widget build(BuildContext context) => IconTile(
    size: 46,
    child: switch (app.icon) {
      null => const DrawnIcon(KatchiIcon.application),
      final bytes => Padding(
        padding: const EdgeInsets.all(5),
        child: Image.memory(
          bytes,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const DrawnIcon(KatchiIcon.application),
        ),
      ),
    },
  );
}
