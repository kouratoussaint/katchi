import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../design_system/design_system.dart';
import 'nearby_devices_section.dart';

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return KatchiPage(
      title: 'Appareils à proximité',
      onBack: () => context.go(AppDestination.home.path),
      children: const [NearbyDevicesSection()],
    );
  }
}
