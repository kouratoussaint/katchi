import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/destinations.dart';
import '../../core/feature_availability.dart';
import '../../design_system/design_system.dart';

/// Sélection des fichiers. Les commandes restent désactivées tant que la
/// sélection réelle n'est pas implémentée.
class SendPage extends StatelessWidget {
  const SendPage({super.key});

  @override
  Widget build(BuildContext context) {
    final wide = context.isWide;
    return KatchiPage(
      title: 'Envoyer des fichiers',
      onBack: () => context.go(AppDestination.home.path),
      children: [
        const FeatureNotice(
          feature: KatchiFeature.fileSelection,
          message:
              'La sélection et l’envoi de fichiers ne sont pas encore '
              'disponibles dans cette version.',
        ),
        if (wide) const _WideSelection() else const _CategoryRow(),
        const SizedBox(height: 16),
        const KatchiCard(
          child: EmptyState(
            icon: Icons.insert_drive_file_outlined,
            title: 'Aucun fichier sélectionné',
            message: 'Les fichiers que vous choisirez s’afficheront ici.',
          ),
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: wide ? null : double.infinity,
            child: FilledButton.icon(
              onPressed: null,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
              label: const Text('Continuer'),
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow();

  static const _categories = [
    (Icons.apps_rounded, 'Tout'),
    (Icons.image_outlined, 'Photos'),
    (Icons.videocam_outlined, 'Vidéos'),
    (Icons.description_outlined, 'Docs'),
  ];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (index, (icon, label)) in _categories.indexed) ...[
          if (index > 0) const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              button: true,
              enabled: false,
              child: Opacity(
                opacity: 0.55,
                child: KatchiCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      Icon(icon, color: KatchiColors.blue),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WideSelection extends StatelessWidget {
  const _WideSelection();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            FilledButton.icon(
              onPressed: null,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Ajouter des fichiers'),
            ),
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.create_new_folder_outlined, size: 20),
              label: const Text('Ajouter un dossier'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Opacity(
          opacity: 0.55,
          child: CustomPaint(
            painter: const _DashedBorderPainter(),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
              child: Column(
                children: [
                  const Icon(
                    Icons.cloud_upload_outlined,
                    size: 38,
                    color: KatchiColors.blue,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Glisser-déposer',
                    textAlign: TextAlign.center,
                    style: textTheme.titleSmall,
                  ),
                  Text(
                    'Bientôt, vous pourrez déposer vos fichiers ici.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = KatchiColors.blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final outline = Path()
      ..addRRect(KatchiRadius.medium.toRRect(Offset.zero & size));
    for (final metric in outline.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 11) {
        canvas.drawPath(metric.extractPath(start, start + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) => false;
}
