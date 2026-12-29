import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../palette.dart';

/// Logo officiel en version horizontale : symbole puis nom.
class KatchiHorizontalLogo extends StatelessWidget {
  const KatchiHorizontalLogo({super.key, this.height = 32});

  final double height;

  @override
  Widget build(BuildContext context) {
    final name = Image.asset(
      'assets/branding/katchi_nom.webp',
      height: height * 0.58,
      filterQuality: FilterQuality.medium,
    );
    return Semantics(
      label: '${AppInfo.name}, ${AppInfo.tagline}',
      image: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/branding/katchi_symbole.webp',
            height: height,
            filterQuality: FilterQuality.medium,
          ),
          const SizedBox(width: 8),
          // Le nom est bleu nuit : en blanc sur fond sombre.
          if (context.palette.dark)
            ColorFiltered(
              colorFilter: const ColorFilter.mode(
                Colors.white,
                BlendMode.srcIn,
              ),
              child: name,
            )
          else
            name,
        ],
      ),
    );
  }
}
