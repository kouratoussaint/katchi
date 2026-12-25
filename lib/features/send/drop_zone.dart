import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_system.dart';

/// Zone de dépôt des ordinateurs.
class DropZone extends StatefulWidget {
  const DropZone({super.key, required this.compact, required this.onDrop});

  final bool compact;
  final ValueChanged<List<String>> onDrop;

  @override
  State<DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<DropZone> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final compact = widget.compact;
    return DropTarget(
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (details) =>
          widget.onDrop([for (final file in details.files) file.path]),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _hovering ? KatchiColors.blueTint : null,
          borderRadius: KatchiRadius.medium,
        ),
        child: CustomPaint(
          painter: const _DashedBorderPainter(),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: compact ? 12 : 24,
              horizontal: 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.cloud_upload_outlined,
                  size: compact ? 28 : 38,
                  color: KatchiColors.blue,
                ),
                const SizedBox(height: 8),
                Text(
                  'Glissez-déposez vos fichiers ici',
                  textAlign: TextAlign.center,
                  style: textTheme.titleSmall,
                ),
                Text(
                  'ou cliquez sur Ajouter des fichiers',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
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
