import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../app/router.dart';
import '../../core/app_info.dart';
import '../../design_system/design_system.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title, style: textTheme.titleMedium),
    );

    return KatchiPage(
      title: AppDestination.settings.label,
      children: [
        section('Sécurité'),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: KatchiLinkTile(
            icon: Icons.verified_user_outlined,
            title: 'Appareils de confiance',
            subtitle: 'Aucun appareil enregistré',
            onTap: () => context.go(AppRoutes.trustedDevices),
          ),
        ),
        const SizedBox(height: 24),
        section('Confidentialité'),
        KatchiCard(
          child: Text(
            '${AppInfo.name} est conçu pour les transferts locaux : sans '
            'compte, sans publicité et sans envoi de vos fichiers vers un '
            'serveur distant.',
            style: textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 24),
        section('À propos'),
        KatchiCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                leading: const Icon(
                  Icons.info_outline_rounded,
                  color: KatchiColors.blue,
                ),
                title: Text(
                  '${AppInfo.name} by ${AppInfo.publisher}',
                  style: textTheme.titleSmall,
                ),
                subtitle: Text(
                  'Version ${AppInfo.version}',
                  style: textTheme.bodySmall,
                ),
              ),
              const Divider(height: 1, color: KatchiColors.border),
              KatchiLinkTile(
                icon: Icons.article_outlined,
                title: 'Licences des composants',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppInfo.name,
                  applicationVersion: AppInfo.version,
                  useRootNavigator: true,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
