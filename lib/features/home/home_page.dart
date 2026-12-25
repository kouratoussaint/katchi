import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/app_info.dart';
import '../../design_system/design_system.dart';
import '../devices/nearby_devices_section.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: wide
            ? const EdgeInsets.fromLTRB(32, 32, 32, 28)
            : const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Align(
          alignment: wide ? Alignment.topLeft : Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: wide
                  ? KatchiLayout.wideMaxWidth
                  : KatchiLayout.mobileMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!wide) ...[
                  const Center(child: KatchiLogo()),
                  const SizedBox(height: 24),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    wide ? 'Bienvenue sur ${AppInfo.name} 👋' : 'Bonjour ! 👋',
                    style: wide
                        ? textTheme.headlineMedium
                        : textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  wide ? AppInfo.tagline : 'Que souhaitez-vous faire ?',
                  style: textTheme.bodyLarge?.copyWith(
                    color: KatchiColors.nightMuted,
                  ),
                ),
                const SizedBox(height: 20),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ActionCard.send(
                          onTap: () => context.go(AppDestination.send.path),
                        ),
                      ),
                      SizedBox(width: wide ? 24 : 14),
                      Expanded(
                        child: ActionCard.receive(
                          onTap: () => context.go(AppDestination.receive.path),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                NearbyDevicesSection(
                  onOpenAll: () => context.go(AppDestination.devices.path),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
