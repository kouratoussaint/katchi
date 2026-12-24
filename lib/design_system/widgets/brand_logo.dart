import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';

/// Logo officiel : symbole, nom et signature.
class KatchiLogo extends StatelessWidget {
  const KatchiLogo({super.key, this.width = 220});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/katchi_logo_signature.png',
      width: width,
      filterQuality: FilterQuality.medium,
      semanticLabel: '${AppInfo.name}, ${AppInfo.tagline}',
    );
  }
}

/// Version horizontale des maquettes ordinateur : symbole puis nom.
class KatchiHorizontalLogo extends StatelessWidget {
  const KatchiHorizontalLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppInfo.name,
      image: true,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/branding/katchi_symbole.png',
            height: 32,
            filterQuality: FilterQuality.medium,
          ),
          const SizedBox(width: 8),
          Image.asset(
            'assets/branding/katchi_nom.png',
            height: 20,
            filterQuality: FilterQuality.medium,
          ),
        ],
      ),
    );
  }
}
