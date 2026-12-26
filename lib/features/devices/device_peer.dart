import 'package:material_ui/material_ui.dart';

import '../../core/models/device.dart';
import '../../design_system/design_system.dart';

/// Appareil à qui envoyer : une pastille, ou une ligne si la place manque.
class DevicePeer extends StatelessWidget {
  const DevicePeer({
    super.key,
    required this.device,
    this.asRow = false,
    this.width = 128,
    required this.onTap,
  });

  final Device device;
  final bool asRow;
  final double width;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final badge = DeviceBadge(
      name: device.name,
      platform: device.platform,
      size: asRow ? 46 : 58,
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: 'Envoyer à ${device.name}, ${device.platform.label}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: KatchiRadius.medium,
        child: asRow
            ? KatchiRow(
                leading: badge,
                title: device.name,
                subtitle: device.platform.label,
              )
            : SizedBox(
                width: width,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      badge,
                      const SizedBox(height: 4),
                      Text(
                        device.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: textTheme.titleSmall?.copyWith(height: 1.2),
                      ),
                      Text(device.platform.label, style: textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
